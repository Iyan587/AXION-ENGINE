<?php
$appName = 'AXION Engine';
$serverTime = date('d M Y • H:i:s');
$phpVersion = PHP_VERSION;
?>
<!doctype html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <meta name="theme-color" content="#080d18">
    <title><?= htmlspecialchars($appName, ENT_QUOTES, 'UTF-8') ?></title>
    <style>
        :root { color-scheme: dark; --bg: #080d18; --panel: #111b2c; --line: #263852; --cyan: #4ed8e8; --text: #f3f7ff; --muted: #8ea2be; }
        * { box-sizing: border-box; }
        body { min-height: 100vh; margin: 0; padding: 28px 18px; display: grid; place-items: center; font-family: Inter, ui-sans-serif, system-ui, -apple-system, sans-serif; color: var(--text); background: radial-gradient(circle at 85% 8%, #143b5c 0, transparent 32rem), radial-gradient(circle at 0% 100%, #25235d 0, transparent 28rem), var(--bg); }
        main { width: min(100%, 680px); padding: clamp(24px, 5vw, 42px); border: 1px solid var(--line); border-radius: 26px; background: linear-gradient(145deg, rgba(23,37,58,.96), rgba(17,27,44,.94)); box-shadow: 0 24px 80px rgba(0,0,0,.32); }
        .brand { display: flex; align-items: center; gap: 13px; margin-bottom: 34px; }
        .mark { width: 48px; height: 48px; display: grid; place-items: center; border: 1px solid #4ed8e8; border-radius: 15px; color: var(--cyan); background: #173b54; font-weight: 800; font-size: 25px; }
        .brand small { display: block; margin-top: 3px; color: var(--muted); font-size: 10px; letter-spacing: .16em; }
        .eyebrow { color: var(--cyan); font-size: 11px; font-weight: 700; letter-spacing: .18em; }
        h1 { margin: 12px 0; font-size: clamp(30px, 7vw, 48px); line-height: 1.08; letter-spacing: -.04em; }
        p { color: var(--muted); line-height: 1.7; }
        .status { display: inline-flex; align-items: center; gap: 9px; margin: 14px 0 26px; padding: 9px 13px; border: 1px solid #245b51; border-radius: 999px; color: #56e0a2; background: #153b35; font-size: 12px; font-weight: 700; }
        .dot { width: 7px; height: 7px; border-radius: 50%; background: #56e0a2; box-shadow: 0 0 14px #56e0a2; }
        .grid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; margin-top: 28px; }
        .item { min-width: 0; padding: 16px; border: 1px solid var(--line); border-radius: 16px; background: rgba(8,19,33,.72); }
        .item span { display: block; margin-bottom: 8px; color: var(--muted); font-size: 10px; letter-spacing: .12em; }
        .item strong { color: var(--cyan); font-size: 16px; overflow-wrap: anywhere; }
        footer { margin-top: 28px; padding-top: 18px; border-top: 1px solid var(--line); color: var(--muted); font-size: 11px; }
        @media (max-width: 420px) { .grid { grid-template-columns: 1fr; } }
    </style>
</head>
<body>
<main>
    <div class="brand">
        <div class="mark">A</div>
        <div><strong>AXION Engine</strong><small>LOCAL PHP WORKSPACE</small></div>
    </div>
    <div class="eyebrow">WELCOME TO YOUR WORKSPACE</div>
    <h1>PHP is ready<br>for your project.</h1>
    <p>File ini disajikan dari folder <strong>htdocs</strong>. Kamu bisa mengganti <code>index.php</code> ini dengan halaman PHP milikmu sendiri.</p>
    <div class="status"><span class="dot"></span> PHP response received</div>
    <section class="grid">
        <div class="item"><span>PHP VERSION</span><strong><?= htmlspecialchars($phpVersion, ENT_QUOTES, 'UTF-8') ?></strong></div>
        <div class="item"><span>SERVER TIME</span><strong><?= htmlspecialchars($serverTime, ENT_QUOTES, 'UTF-8') ?></strong></div>
        <div class="item"><span>DOCUMENT ROOT</span><strong>htdocs/</strong></div>
        <div class="item"><span>DEFAULT ADDRESS</span><strong>127.0.0.1:8080</strong></div>
    </section>
    <footer>AXION Engine • Local development only • Do not expose this development server to the public internet.</footer>
</main>
</body>
</html>
