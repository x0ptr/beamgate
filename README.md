# BeamGate

**WebSockets at Scale. Zero Cloud Bloat.**

A minimalist approach to realtime infrastructure, built strictly on the principle of "Dumb Pipes, Smart Endpoints."

This open-source project demonstrates that you don't need complex Kubernetes meshes, managed services like AWS API Gateway WebSockets, or expensive SaaS providers like Pusher to handle real-time traffic at enterprise scale. Capable of sustaining millions of concurrent connections on a single commodity server (e.g., Hetzner), this architecture splits responsibilities exactly where they belong.

Built on the legendary Erlang/OTP VM, BeamGate acts as an impenetrable, stateful edge—handling connection lifecycle, protocol framing, OOM protection, and lightning-fast PubSub distribution. Meanwhile, your standard, stateless application (e.g. PHP, Python, Node) serves as the single source of truth, retaining full and native control over business logic, authentication, and state mutations. High performance, uncompromising security, and absolutely zero vendor lock-in.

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
