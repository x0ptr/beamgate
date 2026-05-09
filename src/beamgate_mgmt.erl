-module(beamgate_mgmt).
-export([start_link/0, accept_loop/1]).

start_link() ->
    Pid = spawn_link(fun init/0),
    {ok, Pid}.

init() ->
    ensure_pg_started(),
    {ok, LSock} = gen_tcp:listen(8082, [
        binary,
        {active, false},
        {reuseaddr, true},
        {ip, {127, 0, 0, 1}}
    ]),
    accept_loop(LSock).

accept_loop(LSock) ->
    {ok, Socket} = gen_tcp:accept(LSock),
    spawn(fun() -> handle_request(Socket) end),
    accept_loop(LSock).

handle_request(Socket) ->
    case gen_tcp:recv(Socket, 0) of
        {ok, Data} ->
            handle_data(Socket, Data);
        {error, _Reason} ->
            ok
    end,
    gen_tcp:close(Socket).

handle_data(Socket, Data) ->
    case erlang:decode_packet(http_bin, Data, []) of
        {ok, {http_request, 'POST', {abs_path, Path}, _Version}, Rest} ->
            case extract_query_param(Path, <<"uid">>) of
                undefined ->
                    gen_tcp:send(Socket, <<"HTTP/1.1 400 Bad Request\r\n\r\n">>);
                Uid ->
                    route_command(Socket, path_only(Path), Rest, Uid)
            end;
        _ ->
            gen_tcp:send(Socket, <<"HTTP/1.1 400 Bad Request\r\n\r\n">>)
    end.

route_command(Socket, <<"/kick">>, _Rest, Uid) ->
    Pids = get_members(Uid),
    [Pid ! kill_socket || Pid <- Pids],
    gen_tcp:send(Socket, <<"HTTP/1.1 200 OK\r\n\r\nKicked">>);
route_command(Socket, <<"/broadcast">>, Rest, Uid) ->
    case find_body(Rest) of
        {ok, Body} ->
            Pids = get_members(Uid),
            [Pid ! {broadcast, Body} || Pid <- Pids],
            gen_tcp:send(Socket, <<"HTTP/1.1 200 OK\r\n\r\nBroadcasted">>);
        {error, _Reason} ->
            gen_tcp:send(Socket, <<"HTTP/1.1 400 Bad Request\r\n\r\n">>)
    end;
route_command(Socket, _UnknownPath, _Rest, _Uid) ->
    gen_tcp:send(Socket, <<"HTTP/1.1 404 Not Found\r\n\r\n">>).

get_members(Uid) ->
    case catch pg:get_members(users, Uid) of
        Members when is_list(Members) ->
            Members;
        _ ->
            []
    end.

find_body(Data) ->
    case binary:split(Data, <<"\r\n\r\n">>) of
        [_, Body] ->
            {ok, Body};
        _ ->
            {error, missing_body}
    end.

path_only(Path) ->
    case binary:split(Path, <<"?">>) of
        [OnlyPath] ->
            OnlyPath;
        [OnlyPath, _Query] ->
            OnlyPath
    end.

extract_query_param(Path, Key) ->
    case binary:split(Path, <<"?">>) of
        [_OnlyPath] ->
            undefined;
        [_OnlyPath, Query] ->
            find_query_param(binary:split(Query, <<"&">>, [global]), Key)
    end.

find_query_param([], _Key) ->
    undefined;
find_query_param([Pair | Rest], Key) ->
    case binary:split(Pair, <<"=">>) of
        [Key, Value] ->
            decode_query_value(Value);
        _ ->
            find_query_param(Rest, Key)
    end.

decode_query_value(Value) ->
    try
        Decoded = uri_string:unquote(binary_to_list(Value)),
        to_binary(Decoded)
    catch
        _:_ -> Value
    end.

ensure_pg_started() ->
    case pg:start_link(users) of
        {ok, _Pid} -> ok;
        {error, {already_started, _Pid}} -> ok;
        {error, _Reason} -> ok
    end.

to_binary(Value) when is_binary(Value) ->
    Value;
to_binary(Value) when is_list(Value) ->
    list_to_binary(Value).
