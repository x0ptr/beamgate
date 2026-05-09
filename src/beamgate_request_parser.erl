-module(beamgate_request_parser).

-export([extract_headers/2]).

extract_headers(Data, InternalHeaders) ->
    InternalHeadersLower = [
        beamgate_http_utils:lower_bin(beamgate_http_utils:to_binary(H))
        || H <- InternalHeaders
    ],
    case erlang:decode_packet(http_bin, Data, []) of
        {ok, {http_request, _Method, {abs_path, Path}, _Version}, Rest} ->
            SessionId = extract_session_id(Path),
            parse_headers(Rest, #{
                host => undefined,
                ws_key => undefined,
                ws_version => undefined,
                upgrade_websocket => false,
                connection_upgrade => false,
                session_id => SessionId
            }, InternalHeadersLower);
        {more, _Length} ->
            {error, incomplete_request};
        _ ->
            {error, bad_request}
    end.

parse_headers(Data, Acc, InternalHeadersLower) ->
    case erlang:decode_packet(httph_bin, Data, []) of
        {ok, {http_header, _, HeaderName, _, Value}, Rest} ->
            NameLower = beamgate_http_utils:lower_bin(normalize_header_name(HeaderName)),
            NextAcc = case NameLower of
                <<"host">> ->
                    Acc#{host => extract_host_domain(Value)};
                <<"sec-websocket-key">> ->
                    Acc#{ws_key => beamgate_http_utils:trim_binary_ws(beamgate_http_utils:to_binary(Value))};
                <<"sec-websocket-version">> ->
                    Acc#{ws_version => beamgate_http_utils:trim_binary_ws(beamgate_http_utils:to_binary(Value))};
                <<"upgrade">> ->
                    Acc#{
                        upgrade_websocket =>
                            header_has_token(Value, <<"websocket">>) orelse
                            maps:get(upgrade_websocket, Acc)
                    };
                <<"connection">> ->
                    Acc#{
                        connection_upgrade =>
                            header_has_token(Value, <<"upgrade">>) orelse
                            maps:get(connection_upgrade, Acc)
                    };
                _ ->
                    case lists:member(NameLower, InternalHeadersLower) of
                        true -> Acc;
                        false -> Acc
                    end
            end,
            parse_headers(Rest, NextAcc, InternalHeadersLower);
        {ok, http_eoh, _Rest} ->
            case maps:get(host, Acc) of
                undefined ->
                    {error, missing_host};
                Host ->
                    {ok,
                        Host,
                        maps:get(ws_key, Acc),
                        maps:get(ws_version, Acc),
                        maps:get(upgrade_websocket, Acc),
                        maps:get(connection_upgrade, Acc),
                        maps:get(session_id, Acc)}
            end;
        {more, _Length} ->
            {error, incomplete_request};
        _ ->
            {error, bad_header}
    end.

normalize_header_name(Name) when is_atom(Name) ->
    atom_to_binary(Name, utf8);
normalize_header_name(Name) when is_binary(Name) ->
    Name;
normalize_header_name(Name) when is_list(Name) ->
    list_to_binary(Name).

extract_host_domain(HostValue) ->
    HostBinary = beamgate_http_utils:trim_binary_ws(beamgate_http_utils:to_binary(HostValue)),
    case HostBinary of
        <<"[", Rest/binary>> ->
            case binary:split(Rest, <<"]">>) of
                [Domain, _After] -> Domain;
                [Domain] -> Domain;
                _ -> HostBinary
            end;
        _ ->
            case binary:split(HostBinary, <<":">>) of
                [Domain, _Port] -> Domain;
                [Domain] -> Domain
            end
    end.

extract_session_id(Path) ->
    case binary:split(Path, <<"?">>) of
        [_OnlyPath] ->
            <<"anonymous">>;
        [_PathOnly, Query] ->
            find_session_value(binary:split(Query, <<"&">>, [global]))
    end.

find_session_value([]) ->
    <<"anonymous">>;
find_session_value([<<"session=", Value/binary>> | _]) ->
    decode_query_value(Value);
find_session_value([_ | Rest]) ->
    find_session_value(Rest).

decode_query_value(Value) ->
    try
        Decoded = uri_string:unquote(binary_to_list(Value)),
        beamgate_http_utils:to_binary(Decoded)
    catch
        _:_ -> Value
    end.

header_has_token(Value, Token) ->
    Lower = beamgate_http_utils:lower_bin(beamgate_http_utils:to_binary(Value)),
    Tokens = [
        beamgate_http_utils:trim_binary_ws(T)
        || T <- binary:split(Lower, <<",">>, [global])
    ],
    lists:any(fun(T) -> T =:= Token end, Tokens).
