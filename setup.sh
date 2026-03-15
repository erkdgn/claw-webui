#!/bin/bash
# ============================================================
# OpenClaw + Open WebUI — Hızlı Kurulum Script'i
# ============================================================
# Kullanım: chmod +x setup.sh && ./setup.sh
# ============================================================

set -e

BOLD='\033[1m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

echo -e "${CYAN}${BOLD}"
echo "╔═══════════════════════════════════════════════╗"
echo "║   OpenClaw + Open WebUI — Kurulum             ║"
echo "╚═══════════════════════════════════════════════╝"
echo -e "${NC}"

# ── 1. Ön Kontroller ───────────────────────────────────────
echo -e "${BOLD}[1/6] Ön kontroller...${NC}"

if ! command -v docker &>/dev/null; then
  echo -e "${RED}✗ Docker bulunamadı. Docker yükleyin: https://docs.docker.com/get-docker/${NC}"
  exit 1
fi
echo -e "${GREEN}  ✓ Docker mevcut${NC}"

if ! docker compose version &>/dev/null && ! docker-compose version &>/dev/null; then
  echo -e "${RED}✗ Docker Compose bulunamadı.${NC}"
  exit 1
fi
echo -e "${GREEN}  ✓ Docker Compose mevcut${NC}"

# ── 2. .env Dosyası ────────────────────────────────────────
echo -e "\n${BOLD}[2/6] Ortam değişkenleri...${NC}"

if [ ! -f .env ]; then
  cp .env.example .env
  echo -e "${YELLOW}  ⚠ .env dosyası oluşturuldu (.env.example'dan kopyalandı)${NC}"
  echo -e "${YELLOW}    En az bir AI provider API key'i girmeniz gerekiyor!${NC}"
  echo ""

  # İnteraktif API Key girişi
  read -p "  Together AI API Key (boş bırakabilirsiniz): " together_key
  if [ -n "$together_key" ]; then
    sed -i "s/^TOGETHER_API_KEY=.*/TOGETHER_API_KEY=$together_key/" .env
    echo -e "${GREEN}  ✓ Together AI key ayarlandı${NC}"
  fi

  read -p "  OpenRouter API Key (boş bırakabilirsiniz): " openrouter_key
  if [ -n "$openrouter_key" ]; then
    sed -i "s/^OPENROUTER_API_KEY=.*/OPENROUTER_API_KEY=$openrouter_key/" .env
    echo -e "${GREEN}  ✓ OpenRouter key ayarlandı${NC}"
  fi
else
  echo -e "${GREEN}  ✓ .env dosyası mevcut${NC}"
fi

# ── 3. OpenClaw Config ─────────────────────────────────────
echo -e "\n${BOLD}[3/6] OpenClaw yapılandırması...${NC}"

# İlk çalıştırma — config yoksa init config oluştur
echo -e "${GREEN}  ✓ OpenClaw ilk başlatmada otomatik yapılandırılacak${NC}"

# ── 4. Container'ları Başlat ────────────────────────────────
echo -e "\n${BOLD}[4/6] Container'lar başlatılıyor...${NC}"
echo -e "  ${CYAN}(İlk çalıştırmada image'lar indirilecek, birkaç dakika sürebilir)${NC}"

docker compose up -d
echo -e "${GREEN}  ✓ Container'lar başlatıldı${NC}"

# ── 5. Gateway Hazır Olmasını Bekle ─────────────────────────
echo -e "\n${BOLD}[5/6] OpenClaw Gateway başlatılması bekleniyor...${NC}"

MAX_WAIT=60
WAITED=0
while [ $WAITED -lt $MAX_WAIT ]; do
  STATUS=$(docker inspect openclaw-gateway --format '{{.State.Health.Status}}' 2>/dev/null || echo "none")
  if [ "$STATUS" = "healthy" ]; then
    echo -e "${GREEN}  ✓ Gateway hazır!${NC}"
    break
  fi
  echo -ne "\r  ⏳ Bekleniyor... (${WAITED}s / ${MAX_WAIT}s)"
  sleep 5
  WAITED=$((WAITED + 5))
done

if [ $WAITED -ge $MAX_WAIT ]; then
  echo -e "\n${YELLOW}  ⚠ Gateway henüz hazır olmadı, arka planda başlatılıyor olabilir.${NC}"
  echo -e "${YELLOW}    'docker logs openclaw-gateway' ile kontrol edin.${NC}"
fi

# ── 6. Gateway Token'ı Al ve .env'e Yaz ────────────────────
echo -e "\n${BOLD}[6/6] Gateway token alınıyor...${NC}"

sleep 3
GATEWAY_TOKEN=$(docker exec openclaw-gateway node -e "
try {
  const c = require('/home/node/.openclaw/openclaw.json');
  if (c.gateway && c.gateway.auth && c.gateway.auth.token) {
    process.stdout.write(c.gateway.auth.token);
  } else {
    process.stdout.write('');
  }
} catch(e) { process.stdout.write(''); }
" 2>/dev/null || echo "")

if [ -n "$GATEWAY_TOKEN" ] && [ "$GATEWAY_TOKEN" != "" ]; then
  sed -i "s/^GATEWAY_TOKEN=.*/GATEWAY_TOKEN=$GATEWAY_TOKEN/" .env
  echo -e "${GREEN}  ✓ Gateway token alındı ve .env'e yazıldı${NC}"

  # chatCompletions endpoint'ini etkinleştir
  docker exec openclaw-gateway node -e "
  const fs = require('fs');
  const p = '/home/node/.openclaw/openclaw.json';
  try {
    const c = JSON.parse(fs.readFileSync(p, 'utf8'));
    if (!c.gateway) c.gateway = {};
    if (!c.gateway.http) c.gateway.http = {};
    if (!c.gateway.http.endpoints) c.gateway.http.endpoints = {};
    if (!c.gateway.http.endpoints.chatCompletions) c.gateway.http.endpoints.chatCompletions = {};
    c.gateway.http.endpoints.chatCompletions.enabled = true;
    fs.writeFileSync(p, JSON.stringify(c, null, 2));
    console.log('chatCompletions endpoint enabled');
  } catch(e) { console.error(e.message); }
  " 2>/dev/null

  # Gateway'i yeniden başlat (config değişikliği için)
  docker restart openclaw-gateway >/dev/null 2>&1
  echo -e "${GREEN}  ✓ chatCompletions API endpoint'i etkinleştirildi${NC}"

  # Open WebUI'ı da yeniden başlat (yeni token ile)
  sleep 5
  docker restart open-webui >/dev/null 2>&1
else
  echo -e "${YELLOW}  ⚠ Gateway token alınamadı. Gateway başlatıldıktan sonra şu komutu çalıştırın:${NC}"
  echo -e "    ${CYAN}docker exec openclaw-gateway cat /home/node/.openclaw/openclaw.json | python3 -c \"import sys,json; print(json.load(sys.stdin)['gateway']['auth']['token'])\"${NC}"
  echo -e "    ${CYAN}Alınan token'ı .env dosyasındaki GATEWAY_TOKEN= satırına yazın${NC}"
fi

# ── Tamamlandı ──────────────────────────────────────────────
WEBUI_PORT=$(grep "^WEBUI_PORT=" .env 2>/dev/null | cut -d= -f2 || echo "3001")
[ -z "$WEBUI_PORT" ] && WEBUI_PORT=3001

echo ""
echo -e "${GREEN}${BOLD}╔═══════════════════════════════════════════════╗"
echo -e "║   ✅ Kurulum Tamamlandı!                       ║"
echo -e "╚═══════════════════════════════════════════════╝${NC}"
echo ""
echo -e "  ${BOLD}Open WebUI:${NC}  http://localhost:${WEBUI_PORT}"
echo -e "  ${BOLD}Gateway:${NC}     OpenClaw (arka planda)"
echo -e "  ${BOLD}Proxy:${NC}       /v1/models proxy (arka planda)"
echo ""
echo -e "  ${CYAN}İlk kullanımda Open WebUI'da admin hesap oluşturun.${NC}"
echo -e "  ${CYAN}Bağlantılar → OpenAI API bölümünden bağlantıyı kontrol edin.${NC}"
echo ""
echo -e "  ${BOLD}Yararlı komutlar:${NC}"
echo -e "    docker compose logs -f       # Tüm logları izle"
echo -e "    docker compose ps            # Container durumları"
echo -e "    docker compose down          # Durdur"
echo -e "    docker compose down -v       # Durdur + verileri sil"
echo ""
