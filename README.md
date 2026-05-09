# BeamGate

**WebSockets at Scale. Zero Cloud Bloat. Dumb Pipes, Smart Endpoints.**

BeamGate is a lightweight, strictly UNIX-philosophy inspired WebSocket proxy written in Erlang. It terminates long-lived WebSocket connections at the edge on the robust Erlang VM and proxies events statelessly to HTTP endpoints (e.g. PHP, Python, Node).

## Features

- **Dumb Pipes, Smart Endpoints**: Keep the complicated state out of the edge proxy and let it handle pure connectivity, routing to stateless HTTP backends.
- **Strict UNIX Philosophy**: Components do exactly one job effectively (`ws_protocol`, `router`, `webhook_client`, `session`).
- **Secure by Design**: Built-in 1MB boundaries on WebSocket frame ingestion to defeat OOM DoS, secure handshake buffering, HTTP header separation.

## Usage

1. Start your stateless Webhook handler on port `8000`.
2. Start BeamGate.

```bash
$ rebar3 compile
$ rebar3 shell
```
