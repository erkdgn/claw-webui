// ============================================================
// OpenClaw API Proxy
// ============================================================
// OpenClaw gateway /v1/models endpoint'i sunmaz (Control UI HTML döner).
// Bu proxy:
//   GET /v1/models  → Statik model listesi (JSON)
//   POST /v1/chat/completions → OpenClaw gateway'e proxy
//   Diğer tüm istekler → OpenClaw gateway'e proxy
// ============================================================

const http = require('http');
const fs = require('fs');
const path = require('path');

const OPENCLAW_HOST = process.env.OPENCLAW_HOST || 'openclaw-gateway';
const OPENCLAW_PORT = parseInt(process.env.OPENCLAW_PORT || '18789');
const PROXY_PORT = parseInt(process.env.PROXY_PORT || '8000');

// ── Model Listesi ──────────────────────────────────────────
// Bu liste openclaw.json config'indeki models.providers bölümünden türetilir.
// Yeni model eklemek için bu listeye ekleme yapmanız yeterlidir.
// Format: { id: "provider/model-id", name: "Görünen İsim" }
const MODELS = [
  // Together AI
  { id: "together/moonshotai/Kimi-K2.5", name: "Kimi K2.5 (Together)" },
  { id: "together/moonshotai/Kimi-K2-Instruct-0905", name: "Kimi K2 Instruct (Together)" },
  { id: "together/deepseek-ai/DeepSeek-R1", name: "DeepSeek R1 (Together)" },
  { id: "together/deepseek-ai/DeepSeek-V3.1", name: "DeepSeek V3.1 (Together)" },
  { id: "together/meta-llama/Llama-4-Maverick-17B-128E-Instruct-FP8", name: "Llama 4 Maverick (Together)" },
  { id: "together/meta-llama/Llama-4-Scout-17B-16E-Instruct", name: "Llama 4 Scout (Together)" },
  { id: "together/meta-llama/Llama-3.3-70B-Instruct-Turbo", name: "Llama 3.3 70B (Together)" },
  { id: "together/meta-llama/Meta-Llama-3.1-405B-Instruct-Turbo", name: "Llama 3.1 405B (Together)" },
  { id: "together/meta-llama/Meta-Llama-3.1-70B-Instruct-Turbo", name: "Llama 3.1 70B (Together)" },
  { id: "together/Qwen/Qwen2.5-Coder-32B-Instruct", name: "Qwen 2.5 Coder 32B (Together)" },
  { id: "together/Qwen/Qwen2.5-72B-Instruct-Turbo", name: "Qwen 2.5 72B (Together)" },
  { id: "together/Qwen/Qwen3-235B-A22B-fp8-tput", name: "Qwen 3 235B (Together)" },
  { id: "together/Qwen/Qwen3-30B-A3B", name: "Qwen 3 30B (Together)" },
  { id: "together/zai-org/GLM-4.7", name: "GLM 4.7 (Together)" },
  { id: "together/google/gemma-3-27b-it", name: "Gemma 3 27B (Together)" },
  { id: "together/NousResearch/Hermes-3-Llama-3.1-70B-Turbo", name: "Hermes 3 70B (Together)" },
  { id: "together/mistralai/Mistral-Small-24B-Instruct-2501", name: "Mistral Small 24B (Together)" },
  { id: "together/microsoft/Phi-4-multimodal-instruct", name: "Phi 4 Multimodal (Together)" },
  { id: "together/nvidia/Llama-3.1-Nemotron-70B-Instruct-HF", name: "Nemotron 70B (Together)" },
  { id: "together/databricks/dbrx-instruct", name: "DBRX Instruct (Together)" },

  // OpenRouter (örnekler — kendi modellerinizi ekleyin)
  // { id: "openrouter/google/gemini-2.5-flash", name: "Gemini 2.5 Flash (OpenRouter)" },
  // { id: "openrouter/anthropic/claude-3.5-sonnet", name: "Claude 3.5 Sonnet (OpenRouter)" },
];

// ── OpenAI-uyumlu /v1/models yanıtı oluştur ───────────────
function buildModelsResponse() {
  return JSON.stringify({
    object: "list",
    data: MODELS.map(m => ({
      id: m.id,
      object: "model",
      created: Math.floor(Date.now() / 1000),
      owned_by: m.id.split('/')[0], // provider adı
      name: m.name,
    }))
  });
}

let modelsResponse = buildModelsResponse();

// ── HTTP Sunucusu ──────────────────────────────────────────
const server = http.createServer((req, res) => {
  const ts = new Date().toISOString();

  // CORS headers (Open WebUI cross-origin istekleri için)
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');

  if (req.method === 'OPTIONS') {
    res.writeHead(204);
    res.end();
    return;
  }

  // ── /v1/models veya /models → Statik model listesi ──────
  if ((req.url === '/v1/models' || req.url === '/models') && req.method === 'GET') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    res.end(modelsResponse);
    console.log(`${ts} [proxy] GET ${req.url} → 200 (${MODELS.length} models)`);
    return;
  }

  // ── Diğer tüm istekler → OpenClaw gateway'e proxy ───────
  const options = {
    hostname: OPENCLAW_HOST,
    port: OPENCLAW_PORT,
    path: req.url,
    method: req.method,
    headers: {
      ...req.headers,
      host: `${OPENCLAW_HOST}:${OPENCLAW_PORT}`,
    },
  };

  const proxyReq = http.request(options, (proxyRes) => {
    // Gateway'in response header'larını kopyala
    const headers = { ...proxyRes.headers };
    res.writeHead(proxyRes.statusCode, headers);
    proxyRes.pipe(res);
    console.log(`${ts} [proxy] ${req.method} ${req.url} → ${proxyRes.statusCode} (forwarded)`);
  });

  proxyReq.on('error', (e) => {
    console.error(`${ts} [proxy] ERROR ${req.method} ${req.url}: ${e.message}`);
    res.writeHead(502, { 'Content-Type': 'application/json' });
    res.end(JSON.stringify({
      error: {
        message: `OpenClaw gateway unreachable: ${e.message}`,
        type: 'proxy_error',
        code: 'gateway_unavailable',
      }
    }));
  });

  // İstek gövdesini proxy'ye ilet
  req.pipe(proxyReq);
});

// ── Başlat ─────────────────────────────────────────────────
server.listen(PROXY_PORT, '0.0.0.0', () => {
  console.log(`================================================`);
  console.log(`  OpenClaw API Proxy`);
  console.log(`  Listening: http://0.0.0.0:${PROXY_PORT}`);
  console.log(`  Gateway:   http://${OPENCLAW_HOST}:${OPENCLAW_PORT}`);
  console.log(`  Models:    ${MODELS.length} models registered`);
  console.log(`================================================`);
});

// Graceful shutdown
process.on('SIGTERM', () => { server.close(); process.exit(0); });
process.on('SIGINT', () => { server.close(); process.exit(0); });
