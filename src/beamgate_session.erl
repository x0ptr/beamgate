-module(beamgate_session).
-behaviour(gen_server).

-export([start_link/1]).
-export([init/1, handle_call/3, handle_cast/2, handle_info/2, terminate/2]).

-define(INTERNAL_HEADER, <<"beamgate-auth-uid">>).
-define(INTERNAL_SESSION_HEADER, <<"beamgate-auth-session">>).
-define(AUTH_TIMEOUT_MS, 3000).
-define(MAX_INIT_BUFFER_BYTES, 16384).
-define(MAX_WS_BUFFER_BYTES, 1048576). % 1MB max buffer to prevent OOM DOS attacks

start_link(Socket) ->
    gen_server:start_link(?MODULE, [Socket], []).

init([Socket]) ->
    application:ensure_all_started(inets),
    ensure_pg_started(),
    inet:setopts(Socket, [{active, once}, {keepalive, true}]),
    {ok, #{
        client_socket => Socket,
        backend_socket => undefined,
        mode => init,
        init_buffer => <<>>
    }}.

handle_info({tcp, ClientSocket, Data}, #{mode := init, init_buffer := Buffer} = State) ->
    Packet = <<Buffer/binary, Data/binary>>,
    case beamgate_request_parser:extract_headers(
        Packet,
        [?INTERNAL_HEADER, ?INTERNAL_SESSION_HEADER]
    ) of
        {ok, HostDomain, WsKey, WsVersion, UpgradeWs, ConnUpgrade, SessionId} ->
            case beamgate_router:lookup(HostDomain) of
                {ok, TargetPort, WebhookUrl, AuthUrl} ->
                    IsWsAllowed = (WebhookUrl =/= undefined),
                    IsWsRequest = beamgate_ws_protocol:is_upgrade_request(
                        WsKey,
                        WsVersion,
                        UpgradeWs,
                        ConnUpgrade,
                        IsWsAllowed
                    ),
                    case IsWsRequest of
                        true ->
                            handle_websocket_upgrade(
                                ClientSocket,
                                WsKey,
                                WsVersion,
                                SessionId,
                                TargetPort,
                                HostDomain,
                                WebhookUrl,
                                AuthUrl,
                                State#{init_buffer => <<>>}
                            );
                        false ->
                            proxy_http_request(
                                ClientSocket,
                                TargetPort,
                                Packet,
                                State#{init_buffer => <<>>}
                            )
                    end;
                {error, not_found} ->
                    gen_tcp:send(ClientSocket, <<"HTTP/1.1 404 Not Found\r\n\r\n">>),
                    gen_tcp:close(ClientSocket),
                    {stop, normal, State}
            end;
        {error, incomplete_request} ->
            case byte_size(Packet) > ?MAX_INIT_BUFFER_BYTES of
                true ->
                    gen_tcp:send(ClientSocket, <<"HTTP/1.1 400 Bad Request\r\n\r\n">>),
                    gen_tcp:close(ClientSocket),
                    {stop, normal, State};
                false ->
                    inet:setopts(ClientSocket, [{active, once}]),
                    {noreply, State#{init_buffer => Packet}}
            end;
        _ ->
            gen_tcp:send(ClientSocket, <<"HTTP/1.1 400 Bad Request\r\n\r\n">>),
            gen_tcp:close(ClientSocket),
            {stop, normal, State}
    end;

handle_info(
    {tcp, Socket, Data},
    #{mode := http, client_socket := Socket, backend_socket := BackendSocket} = State
) ->
    gen_tcp:send(BackendSocket, Data),
    inet:setopts(Socket, [{active, once}]),
    {noreply, State};

handle_info(
    {tcp, Socket, Data},
    #{mode := http, client_socket := ClientSocket, backend_socket := Socket} = State
) ->
    gen_tcp:send(ClientSocket, Data),
    inet:setopts(Socket, [{active, once}]),
    {noreply, State};

handle_info(
    {tcp, ClientSocket, Data},
    #{mode := websocket, ws_buffer := Buffer} = State
) ->
    NewBuffer = <<Buffer/binary, Data/binary>>,
    if byte_size(NewBuffer) > ?MAX_WS_BUFFER_BYTES ->
        gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1009)),
        gen_tcp:close(ClientSocket),
        {stop, normal, State};
    true ->
        case process_ws_frames(NewBuffer, State) of
            {ok, FinalBuffer} ->
                inet:setopts(ClientSocket, [{active, once}]),
                {noreply, State#{ws_buffer => FinalBuffer}};
            {stop, _Reason} ->
                gen_tcp:close(ClientSocket),
                {stop, normal, State}
        end
    end;

handle_info(kill_socket, #{mode := websocket, client_socket := ClientSocket} = State) ->
    gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1008)),
    gen_tcp:close(ClientSocket),
    {stop, normal, State};

handle_info({broadcast, JsonPayload}, #{mode := websocket, client_socket := ClientSocket} = State) ->
    gen_tcp:send(ClientSocket, beamgate_ws_protocol:text_frame(JsonPayload)),
    {noreply, State};

handle_info({tcp_closed, _Socket}, State) ->
    {stop, normal, State};

handle_info({tcp_error, _Socket, _Reason}, State) ->
    {stop, normal, State};

handle_info({http, {_ReqId, _Result}}, State) ->
    {noreply, State};

handle_info(_UnknownMsg, State) ->
    {noreply, State}.

terminate(_Reason, #{client_socket := ClientSocket, backend_socket := BackendSocket}) ->
    gen_tcp:close(ClientSocket),
    if
        BackendSocket =/= undefined -> gen_tcp:close(BackendSocket);
        true -> ok
    end,
    ok.

handle_call(_Request, _From, State) ->
    {reply, ok, State}.

handle_cast(_Msg, State) ->
    {noreply, State}.

proxy_http_request(ClientSocket, TargetPort, Packet, State) ->
    case gen_tcp:connect("localhost", TargetPort, [binary, {active, once}]) of
        {ok, BackendSocket} ->
            gen_tcp:send(BackendSocket, Packet),
            inet:setopts(ClientSocket, [{active, once}]),
            {noreply, State#{mode => http, backend_socket => BackendSocket}};
        {error, _Reason} ->
            gen_tcp:send(ClientSocket, <<"HTTP/1.1 502 Bad Gateway\r\n\r\n">>),
            gen_tcp:close(ClientSocket),
            {stop, normal, State}
    end.

handle_websocket_upgrade(
    ClientSocket,
    WsKey,
    WsVersion,
    SessionId,
    TargetPort,
    HostDomain,
    WebhookUrl,
    AuthUrl,
    State
) ->
    case WsVersion of
        <<"13">> ->
            AuthResult = beamgate_auth_client:authorize_session(AuthUrl, SessionId, ?AUTH_TIMEOUT_MS),
            case AuthResult of
                {ok, Uid} ->
                    case catch pg:join(users, Uid, self()) of
                        {'EXIT', _Reason} ->
                            gen_tcp:send(ClientSocket, <<"HTTP/1.1 503 Service Unavailable\r\n\r\n">>),
                            gen_tcp:close(ClientSocket),
                            {stop, normal, State};
                        _ ->
                            gen_tcp:send(ClientSocket, beamgate_ws_protocol:build_handshake_response(WsKey)),
                            inet:setopts(ClientSocket, [{active, once}]),
                            {noreply, State#{
                                mode => websocket,
                                target_port => TargetPort,
                                host => HostDomain,
                                webhook_url => WebhookUrl,
                                uid => Uid,
                                session_id => SessionId,
                                ws_buffer => <<>>
                            }}
                    end;
                forbidden ->
                    gen_tcp:send(ClientSocket, <<"HTTP/1.1 401 Unauthorized\r\n\r\n">>),
                    gen_tcp:close(ClientSocket),
                    {stop, normal, State}
            end;
        _ ->
            gen_tcp:send(
                ClientSocket,
                <<"HTTP/1.1 426 Upgrade Required\r\nSec-WebSocket-Version: 13\r\n\r\n">>
            ),
            gen_tcp:close(ClientSocket),
            {stop, normal, State}
    end.

ensure_pg_started() ->
    case pg:start_link(users) of
        {ok, _Pid} -> ok;
        {error, {already_started, _Pid}} -> ok;
        {error, _Reason} -> ok
    end.

process_ws_frames(Buffer, #{client_socket := ClientSocket, webhook_url := WebhookUrl, uid := Uid, session_id := SessionId} = State) ->
    case beamgate_ws_protocol:decode_frame(Buffer) of
         incomplete ->
            {ok, Buffer};
        {{ok, text, UnmaskedText}, Rest} ->
            beamgate_webhook_client:forward_text(WebhookUrl, Uid, SessionId, UnmaskedText),
            process_ws_frames(Rest, State);
        {{ping, PingData}, Rest} ->
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:pong_frame(PingData)),
            process_ws_frames(Rest, State);
        {{close, ClosePayload}, _Rest} ->
            ReplyCode = beamgate_ws_protocol:close_code_from_payload(ClosePayload),
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(ReplyCode)),
            {stop, close};
        {{error, frame_too_large}, _Rest} ->
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1009)),
            {stop, frame_too_large};
        {error, unmasked_client_frame} ->
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1002)),
            {stop, unmasked_client_frame};
        {{error, unsupported_data_type}, _Rest} ->
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1003)),
            {stop, unsupported_data_type};
        {{error, unsupported_frame}, _Rest} ->
            gen_tcp:send(ClientSocket, beamgate_ws_protocol:close_frame(1003)),
            {stop, unsupported_frame};
        {error, _Reason} ->
            {stop, parse_error}
    end.
