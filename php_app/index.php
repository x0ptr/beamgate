<?php
declare(strict_types=1);

$uri = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
$method = $_SERVER['REQUEST_METHOD'];

// WebSocket auth callback from the Erlang beamgate.
if ($uri === '/auth' && $method === 'POST') {
    $session = $_POST['session'] ?? 'anonymous';
    if (!is_string($session) || $session === '') {
        $session = 'anonymous';
    }

    // Demo mapping: every validated session joins one shared room.
    http_response_code(200);
    echo "public_chat";
    exit;
}

// Message webhook from Erlang after a client frame was received.
if ($uri === '/webhook' && $method === 'POST') {
    $uid = $_SERVER['HTTP_BEAMGATE_AUTH_UID'] ?? 'public_chat';
    $session = $_SERVER['HTTP_BEAMGATE_AUTH_SESSION'] ?? 'anonymous';
    if (!is_string($uid) || $uid === '') {
        $uid = 'public_chat';
    }
    if (!is_string($session) || $session === '') {
        $session = 'anonymous';
    }

    $rawPayload = file_get_contents('php://input');
    $data = json_decode($rawPayload, true);
    if (!is_array($data)) {
        $data = [];
    }
    $emoji = htmlspecialchars($data['emoji'] ?? '❓');
    $sender = 'User_' . substr(hash('sha256', $session), 0, 6);

    $broadcastMessage = json_encode([
        'sender' => $sender,
        'emoji'  => $emoji,
        'time'   => date('H:i:s')
    ]);

    $ch = curl_init('http://127.0.0.1:8082/broadcast?uid=' . rawurlencode($uid));
    curl_setopt($ch, CURLOPT_CUSTOMREQUEST, "POST");
    curl_setopt($ch, CURLOPT_POSTFIELDS, $broadcastMessage);
    curl_setopt($ch, CURLOPT_RETURNTRANSFER, true);
    curl_setopt($ch, CURLOPT_TIMEOUT_MS, 500);
    curl_exec($ch);
    curl_close($ch);

    http_response_code(200);
    exit;
}

if ($uri !== '/') {
    http_response_code(404);
    echo "Not Found";
    exit;
}
?>
<!DOCTYPE html>
<html lang="de">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Boring Stack BeamGate Demo</title>
    <style>
        :root {
            --bg-top: #1e2430;
            --bg-bottom: #0f151c;
            --panel: rgba(18, 24, 33, 0.75);
            --text: #e2e8f0;
            --muted: #8b9bb4;
            --accent: #38bdf8;
            --accent-soft: rgba(56, 189, 248, 0.1);
            --border: rgba(255, 255, 255, 0.08);
            --online: #34d399;
            --offline: #f87171;
            --message: rgba(255, 255, 255, 0.03);
            --shadow: 0 25px 50px -12px rgba(0, 0, 0, 0.5);
        }

        * {
            box-sizing: border-box;
        }

        body {
            margin: 0;
            min-height: 100vh;
            font-family: "Avenir Next", "Trebuchet MS", "Segoe UI", sans-serif;
            color: var(--text);
            background: linear-gradient(160deg, var(--bg-top), var(--bg-bottom));
            position: relative;
            overflow-x: hidden;
            display: flex;
            align-items: center;
        }

        body::before,
        body::after {
            content: "";
            position: fixed;
            border-radius: 999px;
            filter: blur(1px);
            z-index: 0;
        }

        body::before {
            width: 36rem;
            height: 36rem;
            right: -10rem;
            top: -12rem;
            background: radial-gradient(circle at center, rgba(56, 189, 248, 0.08), rgba(56, 189, 248, 0));
        }

        body::after {
            width: 30rem;
            height: 30rem;
            left: -8rem;
            bottom: -10rem;
            background: radial-gradient(circle at center, rgba(167, 139, 250, 0.06), rgba(167, 139, 250, 0));
        }

        .layout {
            position: relative;
            z-index: 1;
            width: min(1050px, 100% - 2rem);
            margin: 2rem auto;
            display: grid;
            grid-template-columns: 1.1fr 0.9fr;
            gap: 1.2rem;
            align-items: stretch;
            height: clamp(600px, 85vh, 850px);
        }

        .card {
            background: var(--panel);
            border: 1px solid var(--border);
            border-radius: 20px;
            box-shadow: var(--shadow);
            backdrop-filter: blur(6px);
            animation: cardIn 520ms ease both;
            display: flex;
            flex-direction: column;
            overflow: hidden;
        }

        .intro {
            padding: 2.5rem;
            overflow-y: auto;
        }

        .eyebrow {
            margin: 0;
            color: var(--muted);
            letter-spacing: 0.12em;
            text-transform: uppercase;
            font-size: 0.74rem;
            font-weight: 700;
        }

        .intro h1 {
            margin: 0.65rem 0 0.9rem;
            font-family: "Palatino Linotype", "Book Antiqua", Georgia, serif;
            line-height: 1.1;
            font-size: clamp(1.8rem, 4vw, 2.8rem);
        }

        .beamgate-logo {
            display: inline-flex;
            align-items: center;
            gap: 0.08rem;
            margin: 0.2rem 0 1.5rem;
            padding: 0.5rem 0.8rem;
            border-radius: 8px;
            border: 1px solid rgba(255, 255, 255, 0.12);
            background: rgba(0, 0, 0, 0.4);
            box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.05);
            font-family: "SFMono-Regular", Consolas, "Liberation Mono", Menlo, monospace;
            font-size: clamp(1.05rem, 2.3vw, 1.35rem);
            font-weight: 500;
            letter-spacing: 0.02em;
        }

        .beamgate-logo .angle {
            color: #8b9bb4;
        }

        .beamgate-logo .quote {
            color: #7dd3fc;
        }

        .beamgate-logo .word {
            color: #e2e8f0;
        }

        .lead {
            margin: 0;
            font-size: 1.15rem;
            color: #94a3b8;
            font-weight: 400;
            line-height: 1.6;
        }

        .description {
            margin-top: 1.5rem;
            color: var(--muted);
            line-height: 1.7;
            max-width: 60ch;
            font-size: 0.95rem;
        }

        .stack {
            margin-top: 2rem;
            display: flex;
            flex-wrap: wrap;
            gap: 0.6rem;
        }

        .stack span {
            display: inline-flex;
            align-items: center;
            padding: 0.4rem 0.8rem;
            border-radius: 6px;
            background: rgba(255, 255, 255, 0.05);
            border: 1px solid rgba(255, 255, 255, 0.1);
            color: #cbd5e1;
            font-size: 0.82rem;
            font-family: "SFMono-Regular", Consolas, "Liberation Mono", Menlo, monospace;
        }

        .chat {
            display: flex;
            flex-direction: column;
            overflow: hidden;
            animation-delay: 120ms;
            height: 100%;
        }

        .chat-head {
            display: flex;
            justify-content: space-between;
            align-items: flex-start;
            gap: 1rem;
            padding: 1.25rem;
            border-bottom: 1px solid var(--border);
            background: rgba(0, 0, 0, 0.2);
        }

        .chat-head h2 {
            margin: 0;
            font-size: 1.08rem;
        }

        .chat-head p {
            margin: 0.3rem 0 0;
            color: var(--muted);
            font-size: 0.86rem;
        }

        .status {
            border-radius: 999px;
            font-size: 0.75rem;
            font-weight: 700;
            letter-spacing: 0.02em;
            padding: 0.34rem 0.65rem;
            border: 1px solid transparent;
            white-space: nowrap;
            transition: 220ms ease;
        }

        .status-online {
            background: rgba(52, 211, 153, 0.1);
            border-color: rgba(52, 211, 153, 0.2);
            color: var(--online);
        }

        .status-offline {
            background: rgba(248, 113, 113, 0.1);
            border-color: rgba(248, 113, 113, 0.2);
            color: var(--offline);
        }

        .session-row {
            display: flex;
            gap: 0.5rem;
            align-items: center;
            padding: 0.75rem 1.25rem;
            font-size: 0.8rem;
            color: var(--muted);
            border-bottom: 1px solid var(--border);
            background: rgba(0, 0, 0, 0.1);
        }

        .session-id {
            font-family: "SFMono-Regular", Consolas, "Liberation Mono", Menlo, monospace;
            color: #94a3b8;
            background: rgba(255, 255, 255, 0.05);
            border: 1px solid rgba(255, 255, 255, 0.05);
            border-radius: 4px;
            padding: 0.2rem 0.5rem;
        }

        .messages {
            flex: 1;
            padding: 1.25rem;
            overflow-y: auto;
            display: flex;
            flex-direction: column;
            gap: 0.75rem;
            background: rgba(0, 0, 0, 0.05);
        }

        .message {
            align-self: flex-start;
            max-width: 100%;
            background: var(--message);
            border: 1px solid var(--border);
            border-radius: 8px;
            padding: 0.75rem 1rem;
            animation: messageIn 260ms ease both;
        }

        .message.system {
            background: var(--accent-soft);
            border-color: rgba(56, 189, 248, 0.2);
        }

        .message.other {
            align-self: flex-end;
            background: rgba(148, 163, 184, 0.08); /* slightly distinct greyish tone for others */
            border-color: rgba(148, 163, 184, 0.15);
        }

        .message.other .message-sender {
            color: #94a3b8;
        }

        .message-meta {
            display: flex;
            align-items: center;
            gap: 0.45rem;
            margin-bottom: 0.25rem;
        }

        .message-sender {
            font-size: 0.85rem;
            font-weight: 600;
            color: #e2e8f0;
        }

        .message-time {
            font-size: 0.75rem;
            color: #475569;
        }

        .message-body {
            font-size: 1.5rem;
            line-height: 1.2;
            margin-top: 0.25rem;
        }

        .composer {
            display: grid;
            grid-template-columns: repeat(3, minmax(0, 1fr));
            gap: 0.75rem;
            padding: 1.25rem;
            border-top: 1px solid var(--border);
            background: rgba(0, 0, 0, 0.2);
        }

        .emoji-button {
            border: 1px solid rgba(255, 255, 255, 0.08);
            background: rgba(255, 255, 255, 0.03);
            border-radius: 8px;
            min-height: 54px;
            font-size: 1.5rem;
            cursor: pointer;
            transition: all 150ms ease;
            color: inherit;
        }

        .emoji-button:hover {
            transform: translateY(-2px);
            border-color: var(--accent);
            background: rgba(255, 255, 255, 0.08);
        }

        .emoji-button:active {
            transform: translateY(0);
        }

        @media (max-width: 900px) {
            body {
                align-items: flex-start;
            }

            .layout {
                grid-template-columns: 1fr;
                width: min(760px, 100% - 1rem);
                margin: 1rem auto;
                height: auto;
            }

            .intro {
                padding: 1.4rem;
                overflow-y: visible;
            }

            .chat {
                height: 66vh;
            }
        }

        @keyframes cardIn {
            from {
                opacity: 0;
                transform: translateY(12px);
            }
            to {
                opacity: 1;
                transform: translateY(0);
            }
        }

        @keyframes messageIn {
            from {
                opacity: 0;
                transform: translateY(6px) scale(0.99);
            }
            to {
                opacity: 1;
                transform: translateY(0) scale(1);
            }
        }
    </style>
</head>
<body>

<main class="layout">
    <section class="intro card">
        <p class="eyebrow">Architectural Showcase</p>
        <h1>The Stateful Edge & WebSocket Gateway. Zero Cloud Bloat.</h1>
        <div class="beamgate-logo" aria-label="BeamGate logo in erlang syntax">
            <span class="angle">&lt;&lt;</span><span class="quote">"</span><span class="word">beamgate</span><span class="quote">"</span><span class="angle">&gt;&gt;</span>
        </div>
        <p class="lead">A minimalist approach to realtime infrastructure and API routing, built strictly on the principle of "Dumb Pipes, Smart Endpoints."</p>
        <p class="description">
            This open-source project demonstrates that you don't need complex Kubernetes meshes, managed API Gateways, or expensive SaaS providers like Pusher to handle enterprise-scale traffic. Capable of sustaining millions of concurrent connections on a single commodity server (e.g., Hetzner), BeamGate is more than just a WebSocket server—it is a robust, highly extensible edge router. It splits responsibilities exactly where they belong.
        </p>
        <p class="description" style="margin-top: 1rem;">
            Built on the legendary Erlang/OTP VM, BeamGate acts as an impenetrable, stateful edge. It handles reverse proxying, HTTP routing, long-lived connection lifecycle, protocol framing, OOM protection, and lightning-fast PubSub distribution. Meanwhile, your standard, stateless application (e.g., PHP, Python, Go) serves as the single source of truth, retaining full native control over business logic, authentication, and state mutations. High performance, uncompromising security, and absolutely zero vendor lock-in. Use it as a drop-in alternative to expensive cloud infrastructure, or as a rock-solid foundation for your own custom edge logic.
        </p>
        <div class="stack">
            <span>Erlang/OTP Edge</span>
            <span>Dumb Pipes, Smart Endpoints</span>
            <span>Stateless PHP Auth</span>
            <span>Unix Philosophy</span>
        </div>
    </section>

    <section class="chat card">
        <header class="chat-head">
            <div>
                <h2>Live Capability Demo</h2>
                <p>Deterministic sender identity via stateless session hashes.</p>
            </div>
            <span id="status" class="status status-offline">Offline</span>
        </header>
        <div class="session-row">
            Session:
            <span id="sessionPreview" class="session-id">loading</span>
        </div>
        <div id="messages" class="messages"></div>
        <footer class="composer">
            <button type="button" class="emoji-button" onclick="sendEmoji('🚀')" aria-label="Send rocket emoji">🚀</button>
            <button type="button" class="emoji-button" onclick="sendEmoji('😂')" aria-label="Send laugh emoji">😂</button>
            <button type="button" class="emoji-button" onclick="sendEmoji('👍')" aria-label="Send thumbs up emoji">👍</button>
        </footer>
    </section>
</main>

<script>
    const statusEl = document.getElementById('status');
    const messagesEl = document.getElementById('messages');
    const sessionPreviewEl = document.getElementById('sessionPreview');
    let ws;
    let reconnectAttempts = 0;

    function buildSessionId() {
        if (window.crypto && typeof window.crypto.randomUUID === 'function') {
            return window.crypto.randomUUID();
        }
        return `${Date.now()}-${Math.random().toString(36).slice(2, 12)}`;
    }

    function getOrCreateSessionId() {
        const storageKey = 'beamgateSessionId';
        const existing = localStorage.getItem(storageKey);
        if (existing) {
            return existing;
        }
        const next = buildSessionId();
        localStorage.setItem(storageKey, next);
        return next;
    }

    const sessionId = getOrCreateSessionId();
    sessionPreviewEl.textContent = sessionId.slice(0, 14) + '...';

    // Compute our expected deterministic sender ID locally so we can align our messages
    let mySenderId = '';
    async function initIdentity() {
        if (!window.crypto || !window.crypto.subtle) return;
        const msgBuffer = new TextEncoder().encode(sessionId);
        const hashBuffer = await crypto.subtle.digest('SHA-256', msgBuffer);
        const hashArray = Array.from(new Uint8Array(hashBuffer));
        const hashHex = hashArray.map(b => b.toString(16).padStart(2, '0')).join('');
        mySenderId = 'User_' + hashHex.substring(0, 6);
    }
    initIdentity();

    function setStatus(connected) {
        if (connected) {
            statusEl.textContent = 'Connected';
            statusEl.classList.remove('status-offline');
            statusEl.classList.add('status-online');
            return;
        }

        statusEl.textContent = 'Offline';
        statusEl.classList.remove('status-online');
        statusEl.classList.add('status-offline');
    }

    function connect() {
        const wsProto = window.location.protocol === 'https:' ? 'wss' : 'ws';
        const wsHost = window.location.hostname || 'localhost';
        // Demo: session is sent in the ws query so Erlang can forward it to /auth.
        ws = new WebSocket(`${wsProto}://${wsHost}:8080/chat?session=${encodeURIComponent(sessionId)}`);

        ws.onopen = () => {
            setStatus(true);
            reconnectAttempts = 0;
            appendMessage('System', 'Mit Erlang BeamGate verbunden. 🟢');
        };

        ws.onmessage = (event) => {
            try {
                const data = JSON.parse(event.data);
                appendMessage(data.sender, data.emoji, data.time);
            } catch (e) {
                console.error("Ungültiger Frame empfangen:", event.data);
            }
        };

        ws.onclose = (event) => {
            setStatus(false);

            if (event.code !== 1008) {
                const timeout = Math.min(1000 * (2 ** reconnectAttempts), 10000);
                appendMessage('System', `Verbindung verloren. Reconnect in ${timeout/1000}s... 🔴`);
                setTimeout(connect, timeout);
                reconnectAttempts++;
            } else {
                appendMessage('System', 'Vom Server abgemeldet (Kicked). ⛔');
            }
        };
    }

    function sendEmoji(emoji) {
        if (ws && ws.readyState === WebSocket.OPEN) {
            ws.send(JSON.stringify({ emoji: emoji }));
        }
    }

    function appendMessage(sender, text, time = '') {
        const message = document.createElement('article');
        message.className = 'message';

        if (sender === 'System') {
            message.classList.add('system');
        } else if (mySenderId && sender !== mySenderId) {
            message.classList.add('other');
        }

        const meta = document.createElement('div');
        meta.className = 'message-meta';

        const senderEl = document.createElement('span');
        senderEl.className = 'message-sender';
        senderEl.textContent = sender;

        const timeEl = document.createElement('span');
        timeEl.className = 'message-time';
        timeEl.textContent = time;

        const body = document.createElement('div');
        body.className = 'message-body';
        body.textContent = text;

        meta.appendChild(senderEl);
        if (time) {
            meta.appendChild(timeEl);
        }

        message.appendChild(meta);
        message.appendChild(body);
        messagesEl.appendChild(message);
        messagesEl.scrollTop = messagesEl.scrollHeight;
    }

    connect();
</script>

</body>
</html>