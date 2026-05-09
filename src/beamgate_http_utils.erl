-module(beamgate_http_utils).

-export([to_binary/1, trim_binary_ws/1, lower_bin/1]).

to_binary(Value) when is_binary(Value) ->
    Value;
to_binary(Value) when is_list(Value) ->
    list_to_binary(Value).

trim_binary_ws(Bin) when is_binary(Bin) ->
    case Bin of
        <<>> -> <<>>;
        _ -> list_to_binary(string:trim(binary_to_list(Bin)))
    end.

lower_bin(Value) when is_binary(Value) ->
    list_to_binary(string:lowercase(binary_to_list(Value))).
