-module(beamgate_ws_protocol).

-export([
    is_upgrade_request/5,
    build_handshake_response/1,
    decode_frame/1,
    close_frame/1,
    close_code_from_payload/1,
    text_frame/1,
    pong_frame/1
]).

-define(WS_MAGIC, <<"258EAFA5-E914-47DA-95CA-C5AB0DC85B11">>).

is_upgrade_request(WsKey, WsVersion, UpgradeWs, ConnUpgrade, IsWsAllowed) ->
    IsWsAllowed andalso
    UpgradeWs andalso
    ConnUpgrade andalso
    is_valid_ws_key(WsKey) andalso
    WsVersion =/= undefined.

build_handshake_response(WsKey) ->
    Hash = crypto:hash(sha, <<WsKey/binary, ?WS_MAGIC/binary>>),
    AcceptKey = base64:encode(Hash),
    [
        <<"HTTP/1.1 101 Switching Protocols\r\n">>,
        <<"Upgrade: websocket\r\n">>,
        <<"Connection: Upgrade\r\n">>,
        <<"Sec-WebSocket-Accept: ">>, AcceptKey, <<"\r\n\r\n">>
    ].

close_frame(Code) when is_integer(Code) ->
    <<1:1, 0:3, 8:4, 0:1, 2:7, Code:16>>.

close_code_from_payload(<<Code:16, _Rest/binary>>) ->
    Code;
close_code_from_payload(_) ->
    1000.

decode_frame(<<_Fin:1, _Rsv:3, _Opcode:4, 0:1, _Len:7, _Rest/binary>>) ->
    {error, unmasked_client_frame};

%% Payload Length <= 125
decode_frame(<<Fin:1, Rsv:3, Opcode:4, 1:1, Len:7, MaskKey:4/binary, Payload:Len/binary, Rest/binary>>) when Len =< 125 ->
    {handle_frame(Fin, Rsv, Opcode, unmask(Payload, MaskKey, <<>>)), Rest};

%% Payload Length 126 (2 byte extended length)
decode_frame(<<Fin:1, Rsv:3, Opcode:4, 1:1, 126:7, Len:16, MaskKey:4/binary, Payload:Len/binary, Rest/binary>>) ->
    {handle_frame(Fin, Rsv, Opcode, unmask(Payload, MaskKey, <<>>)), Rest};

%% Payload Length 127 (8 byte extended length)
decode_frame(<<Fin:1, Rsv:3, Opcode:4, 1:1, 127:7, Len:64, MaskKey:4/binary, Payload:Len/binary, Rest/binary>>) ->
    {handle_frame(Fin, Rsv, Opcode, unmask(Payload, MaskKey, <<>>)), Rest};

decode_frame(_Data) ->
    incomplete.

handle_frame(1, 0, 1, Payload) -> {ok, text, Payload};
handle_frame(1, 0, 2, Payload) -> {ok, binary, Payload};
handle_frame(1, 0, 8, Payload) -> {close, Payload};
handle_frame(1, 0, 9, Payload) -> {ping, Payload};
handle_frame(_Fin, _Rsv, _Opcode, _Payload) -> {error, unsupported_frame}.

text_frame(Payload0) ->
    Payload = iolist_to_binary(Payload0),
    PayloadSize = byte_size(Payload),
    Header = if
        PayloadSize =< 125 ->
            <<1:1, 0:3, 1:4, 0:1, PayloadSize:7>>;
        PayloadSize =< 65535 ->
            <<1:1, 0:3, 1:4, 0:1, 126:7, PayloadSize:16>>;
        true ->
            <<1:1, 0:3, 1:4, 0:1, 127:7, PayloadSize:64>>
    end,
    <<Header/binary, Payload/binary>>.

pong_frame(Payload) when is_binary(Payload) ->
    <<1:1, 0:3, 10:4, 0:1, (byte_size(Payload)):7, Payload/binary>>.

is_valid_ws_key(undefined) ->
    false;
is_valid_ws_key(WsKey) ->
    try
        byte_size(base64:decode(WsKey)) =:= 16
    catch
        _:_ -> false
    end.

unmask(<<>>, _, Acc) ->
    Acc;
unmask(<<A:8, B:8, C:8, D:8, Rest/binary>>, <<MA:8, MB:8, MC:8, MD:8>> = Key, Acc) ->
    unmask(Rest, Key, <<Acc/binary, (A bxor MA):8, (B bxor MB):8, (C bxor MC):8, (D bxor MD):8>>);
unmask(<<A:8, Rest/binary>>, <<MA:8, MB:8, MC:8, MD:8>>, Acc) ->
    unmask(Rest, <<MB:8, MC:8, MD:8, MA:8>>, <<Acc/binary, (A bxor MA):8>>).
