-module(beamgate_webhook_client).

-export([forward_text/4]).

-define(INTERNAL_HEADER, "beamgate-auth-uid").
-define(INTERNAL_SESSION_HEADER, "beamgate-auth-session").

forward_text(WebhookUrl, Uid, SessionId, Payload) ->
    Headers = [
        {?INTERNAL_HEADER, binary_to_list(Uid)},
        {?INTERNAL_SESSION_HEADER, binary_to_list(SessionId)}
    ],
    httpc:request(
        post,
        {WebhookUrl, Headers, "application/json", binary_to_list(Payload)},
        [],
        [{sync, false}]
    ),
    ok.
