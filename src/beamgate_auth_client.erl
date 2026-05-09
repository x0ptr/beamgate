-module(beamgate_auth_client).

-export([authorize_session/3]).

authorize_session(undefined, _SessionId, _TimeoutMs) ->
    {ok, <<"public">>};
authorize_session(AuthUrl, SessionId, TimeoutMs) ->
    Body = "session=" ++ encode_form_value(SessionId),
    case httpc:request(
        post,
        {AuthUrl, [], "application/x-www-form-urlencoded", Body},
        [{timeout, TimeoutMs}],
        []
    ) of
        {ok, {{_HttpVersion, 200, _ReasonPhrase}, _, ResponseBody}} ->
            RawUid = string:trim(list_to_binary(ResponseBody)),
            case RawUid of
                <<>> -> {ok, <<"public">>};
                _ -> {ok, RawUid}
            end;
        _ ->
            forbidden
    end.

encode_form_value(SessionId) when is_binary(SessionId) ->
    uri_string:quote(binary_to_list(SessionId));
encode_form_value(SessionId) when is_list(SessionId) ->
    uri_string:quote(SessionId).
