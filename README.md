# BeamGate

**The Stateful Edge & WebSocket Gateway. Zero Cloud Bloat.**

A minimalist approach to realtime infrastructure and API routing, built strictly on the principle of "Dumb Pipes, Smart Endpoints."

This open-source project demonstrates that you don't need complex Kubernetes meshes, managed API Gateways, or expensive SaaS providers like Pusher to handle enterprise-scale traffic. Capable of sustaining millions of concurrent connections on a single commodity server (e.g., Hetzner), BeamGate is more than just a WebSocket server—it is a robust, highly extensible edge router. It splits responsibilities exactly where they belong.

Built on the legendary Erlang/OTP VM, BeamGate acts as an impenetrable, stateful edge. It handles reverse proxying, HTTP routing, long-lived connection lifecycle, protocol framing, OOM protection, and lightning-fast PubSub distribution. Meanwhile, your standard, stateless application (e.g., PHP, Python, Go) serves as the single source of truth, retaining full native control over business logic, authentication, and state mutations.

High performance, uncompromising security, and absolutely zero vendor lock-in. Use it as a drop-in alternative to expensive cloud infrastructure, or as a rock-solid foundation for your own custom edge logic.

## Features

- **The Unified Edge**: Seamlessly handles both stateless HTTP reverse proxying and stateful WebSocket connections on the same port.
- **Dumb Pipes, Smart Endpoints**: Keeps complex state management out of the edge proxy. BeamGate handles pure connectivity and framing, deferring all business logic and auth to your stateless HTTP backends via Webhooks.
- **A Hackable Foundation**: Built with clean Erlang OTP principles. It's not a black box—it's a starting point designed to be easily extended with your own custom routing, protocols, or edge logic.
- **Strict UNIX Philosophy**: Components do exactly one job effectively (TCP acceptor, router, protocol decoder, webhook client).
- **Secure by Design**: Built-in payload boundaries on WebSocket frame ingestion to defeat OOM DoS, secure handshake buffering, and strict HTTP header sanitization (preventing spoofing).

## Usage

1. Start your stateless Webhook handler on port `8000`.
2. Start BeamGate:

```bash
$ rebar3 compile
$ rebar3 shell
```
