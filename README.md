# 🦀 Claw-WebUI — OpenClaw + Open WebUI Entegrasyonu

Docker ile tek komutla çalıştırılabilen **OpenClaw AI Gateway** + **Open WebUI** chat arayüzü entegrasyonu.

```
Kullanıcı → Open WebUI (chat arayüzü)
                 ↓
          API Proxy (/v1/models compat)
                 ↓
         OpenClaw Gateway (multi-provider)
                 ↓
    Together / OpenRouter / OpenAI / Anthropic
```

---

## 🚀 Hızlı Başlangıç

```bash
# 1. Klasöre gir
cd claw-webui

# 2. Setup script'ini çalıştır
chmod +x setup.sh
./setup.sh

# 3. Tarayıcıyı aç
open http://localhost:3001
```

> **Manuel kurulum** tercih ediyorsanız aşağıdaki adımları takip edin.

---

## 📋 Manuel Kurulum

### Gereksinimler

- Docker Engine 20.10+
- Docker Compose v2+
- En az bir AI provider API key'i (Together AI, OpenRouter, OpenAI veya Anthropic)

### 1. Ortam Değişkenlerini Ayarla

```bash
cp .env.example .env
nano .env   # API key'leri girin
```

En az bir provider key'i zorunludur:

| Provider | Env Değişkeni | Nereden Alınır |
|----------|--------------|----------------|
| **Together AI** (önerilen) | `TOGETHER_API_KEY` | [api.together.ai/settings](https://api.together.ai/settings/api-keys) |
| **OpenRouter** | `OPENROUTER_API_KEY` | [openrouter.ai/settings](https://openrouter.ai/settings/keys) |
| **OpenAI** | `OPENAI_API_KEY` | [platform.openai.com](https://platform.openai.com/api-keys) |
| **Anthropic** | `ANTHROPIC_API_KEY` | [console.anthropic.com](https://console.anthropic.com/settings/keys) |

### 2. Container'ları Başlat

```bash
docker compose up -d
```

İlk çalıştırmada image'lar indirilir (~3-5 dakika).

### 3. Gateway Token'ı Al

OpenClaw ilk başlatıldığında otomatik bir auth token üretir. Bu token'ı almanız gerekir:

```bash
# Gateway hazır olmasını bekle
docker compose logs -f openclaw   # "listening on" mesajını bekle, Ctrl+C ile çık

# Token'ı al
docker exec openclaw-gateway node -e "
  const c = require('/home/node/.openclaw/openclaw.json');
  console.log(c.gateway.auth.token);
"
```

Çıktıdaki token'ı `.env` dosyasına yazın:

```env
GATEWAY_TOKEN=abc123def456...
```

### 4. ChatCompletions API'yi Etkinleştir

OpenClaw'ın `/v1/chat/completions` endpoint'i varsayılan olarak **kapalıdır**. Etkinleştirmek için:

```bash
docker exec openclaw-gateway node -e "
  const fs = require('fs');
  const p = '/home/node/.openclaw/openclaw.json';
  const c = JSON.parse(fs.readFileSync(p, 'utf8'));
  if (!c.gateway.http) c.gateway.http = {};
  if (!c.gateway.http.endpoints) c.gateway.http.endpoints = {};
  c.gateway.http.endpoints.chatCompletions = { enabled: true };
  fs.writeFileSync(p, JSON.stringify(c, null, 2));
  console.log('✓ chatCompletions enabled');
"
```

> `setup.sh` kullanırsanız bu adım otomatik yapılır.

### 5. Container'ları Yeniden Başlat

```bash
docker compose restart
```

### 6. Open WebUI'ı Aç

`http://localhost:3001` adresine gidin. İlk açılışta:

1. **Admin hesabı oluşturun** (email + şifre)
2. **Admin Panel → Settings → Connections** bölümüne gidin
3. OpenAI API ayarlarını kontrol edin:
   - **URL:** `http://openclaw-proxy:8000/v1`
   - **API Key:** `.env` dosyasındaki `GATEWAY_TOKEN` değeri
4. Model listesinde 20 model görünmeli

---

## 🏗️ Mimari

```
┌─────────────────────────────────────────────────────────────┐
│  Docker Network (claw-net)                                  │
│                                                             │
│  ┌────────────────┐                                         │
│  │  Open WebUI     │ :3001 (host'a açık)                    │
│  │  (chat arayüzü) │                                        │
│  └───────┬────────┘                                         │
│          │ GET /v1/models                                    │
│          │ POST /v1/chat/completions                         │
│          ↓                                                   │
│  ┌────────────────┐                                         │
│  │  API Proxy      │ :8000 (iç)                             │
│  │  (Node.js)      │                                        │
│  │                  │                                        │
│  │  /v1/models →    │← Statik model listesi (JSON)          │
│  │  diğer istekler →│→ OpenClaw'a proxy                     │
│  └───────┬────────┘                                         │
│          │                                                   │
│          ↓                                                   │
│  ┌────────────────┐                                         │
│  │  OpenClaw       │ :18789 (iç)                            │
│  │  Gateway        │                                        │
│  │                  │→ Together AI                           │
│  │                  │→ OpenRouter                            │
│  │                  │→ OpenAI / Anthropic                    │
│  └────────────────┘                                         │
└─────────────────────────────────────────────────────────────┘
```

### Neden Proxy Gerekli?

OpenClaw gateway `chatCompletions` endpoint'i (`/v1/chat/completions`) sunar ama `/v1/models` endpoint'i **sunmaz** — bu URL'de Control UI (HTML dashboard) döner. Open WebUI ise model listesi için `/v1/models` endpoint'ini sorgular.

**API Proxy** bu uyumsuzluğu çözer:
- `GET /v1/models` → OpenClaw config'deki modellerin statik JSON listesi
- Diğer tüm istekler → Doğrudan OpenClaw gateway'e proxy

---

## 📁 Dosya Yapısı

```
claw-webui/
├── docker-compose.yml          # 3 servis: openclaw + proxy + open-webui
├── proxy/
│   └── server.js               # API proxy (Node.js — /v1/models compat)
├── .env.example                # Ortam değişkenleri şablonu
├── .env                        # Gerçek ayarlar (gitignore'da)
├── setup.sh                    # Otomatik kurulum script'i
├── openclaw-config.example.json # Örnek OpenClaw yapılandırması
├── .gitignore                  # .env ve data klasörlerini dışlar
└── README.md                   # Bu dosya
```

---

## ⚙️ Yapılandırma

### Ortam Değişkenleri (.env)

| Değişken | Varsayılan | Açıklama |
|----------|-----------|----------|
| `TOGETHER_API_KEY` | — | Together AI API key |
| `OPENROUTER_API_KEY` | — | OpenRouter API key |
| `OPENAI_API_KEY` | — | OpenAI API key |
| `ANTHROPIC_API_KEY` | — | Anthropic API key |
| `GATEWAY_TOKEN` | `changeme` | OpenClaw gateway auth token |
| `WEBUI_PORT` | `3001` | Open WebUI erişim portu |
| `WEBUI_AUTH` | `true` | Login ekranı (`true`/`false`) |
| `WEBUI_NAME` | `OpenClaw Chat` | WebUI başlık adı |

### Yeni Model Ekleme

`proxy/server.js` dosyasındaki `MODELS` dizisine ekleyin:

```javascript
const MODELS = [
  // Mevcut modeller...
  
  // Yeni model ekle:
  { id: "together/yeni-provider/model-id", name: "Model Adı (Provider)" },
  { id: "openrouter/google/gemini-2.5-flash", name: "Gemini 2.5 Flash (OpenRouter)" },
];
```

Değişiklik sonrası proxy'yi yeniden başlatın:

```bash
docker compose restart proxy
```

### OpenClaw Config Düzenleme

Gateway config'i container içinde `/home/node/.openclaw/openclaw.json` konumundadır:

```bash
# Config'i görüntüle
docker exec openclaw-gateway cat /home/node/.openclaw/openclaw.json | python3 -m json.tool

# Config'i düzenle (host'ta)
docker cp openclaw-gateway:/home/node/.openclaw/openclaw.json ./temp-config.json
nano ./temp-config.json
docker cp ./temp-config.json openclaw-gateway:/home/node/.openclaw/openclaw.json
docker compose restart openclaw
```

---

## 🔧 Sorun Giderme

### Model listesi boş

**Neden:** Open WebUI eski ayarları cache'liyor olabilir.

```bash
# 1. Proxy log'larını kontrol et
docker logs openclaw-proxy

# 2. Proxy'nin model listesi döndürdüğünü doğrula
curl http://localhost:3001/openai/models  # Open WebUI üzerinden

# 3. Open WebUI volume'unu sıfırla (⚠️ tüm sohbet geçmişi silinir)
docker compose down -v
docker compose up -d
```

### "Connection error" hatası

**Neden:** Gateway henüz hazır değil veya token yanlış.

```bash
# 1. Gateway durumunu kontrol et
docker exec openclaw-gateway node openclaw.mjs gateway health

# 2. Token doğrulama
docker exec openclaw-gateway node -e "
  const c = require('/home/node/.openclaw/openclaw.json');
  console.log('Token:', c.gateway.auth.token);
  console.log('chatCompletions:', c.gateway?.http?.endpoints?.chatCompletions?.enabled);
"

# 3. API'yi doğrudan test et
TOKEN=$(docker exec openclaw-gateway node -e "console.log(require('/home/node/.openclaw/openclaw.json').gateway.auth.token)")
curl -X POST http://localhost:8080/v1/chat/completions \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{"model":"together/moonshotai/Kimi-K2.5","messages":[{"role":"user","content":"test"}]}'
```

### Gateway "model not allowed" hatası

**Neden:** Model, OpenClaw config'de tanımlı değil.

```bash
# Mevcut modelleri listele
docker exec openclaw-gateway node openclaw.mjs models list
```

### Container'lar başlamıyor

```bash
# Detaylı log'ları incele
docker compose logs -f

# Belirli bir container'ın log'ları
docker compose logs -f openclaw
docker compose logs -f proxy
docker compose logs -f open-webui
```

---

## 📌 Yararlı Komutlar

```bash
# Container durumları
docker compose ps

# Tüm log'ları izle
docker compose logs -f

# Belirli container'ı yeniden başlat
docker compose restart openclaw
docker compose restart proxy
docker compose restart open-webui

# Tümünü durdur
docker compose down

# Tümünü durdur + verileri sil
docker compose down -v

# Gateway'e CLI komut gönder
docker exec openclaw-gateway node openclaw.mjs models list
docker exec openclaw-gateway node openclaw.mjs gateway health
docker exec openclaw-gateway node openclaw.mjs status
```

---

## 📄 Lisans

Bu entegrasyon paketi, [OpenClaw](https://openclaw.ai) ve [Open WebUI](https://openwebui.com) projelerini bağlar. Her iki projenin kendi lisans koşulları geçerlidir.
