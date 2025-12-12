#!/bin/bash

# SecuStack Observer - Tam Kaldırma Scripti
# TÜM container'ları, volume'ları ve verileri siler (GERİ ALINAMAZ)

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${RED}⚠️  SecuStack Observer - TAM KALDIRMA${NC}"
echo -e "${RED}══════════════════════════════════════${NC}"
echo ""
echo -e "${YELLOW}Bu işlem şunları SİLECEK:${NC}"
echo "  - Tüm Docker container'ları"
echo "  - Tüm Docker volume'ları"
echo "  - Elasticsearch verileri"
echo "  - Logstash konfigürasyonları"
echo "  - Tüm loglar"
echo ""
echo -e "${RED}⚠️  BU İŞLEM GERİ ALINAMAZ!${NC}"
echo ""

# Onay iste
read -p "Devam etmek istediğinize emin misiniz? (evet/hayır): " -r
echo

if [[ ! $REPLY =~ ^[Ee][Vv][Ee][Tt]$ ]]; then
    echo "İşlem iptal edildi."
    exit 0
fi

echo ""
echo -e "${YELLOW}Kaldırma işlemi başlatılıyor...${NC}"
echo ""

# Proje dizinini bul
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"

cd "$PROJECT_DIR"

# Docker Compose komutunu belirle
if docker compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker compose"
elif docker-compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker-compose"
else
    echo -e "${RED}❌ Docker Compose bulunamadı!${NC}"
    exit 1
fi

# Nginx container'ını durdur ve sil
echo -e "${YELLOW}[1/4] Nginx container'ı kaldırılıyor...${NC}"
docker stop nginx-proxy 2>/dev/null || true
docker rm nginx-proxy 2>/dev/null || true
docker rmi nginx:alpine 2>/dev/null || true
echo -e "${GREEN}✅ Nginx kaldırıldı${NC}"

# Flask API container'ını durdur ve sil
echo -e "${YELLOW}[2/4] Flask API container'ı kaldırılıyor...${NC}"
docker stop flask-api 2>/dev/null || true
docker rm flask-api 2>/dev/null || true
docker rmi flask-api:latest 2>/dev/null || true
echo -e "${GREEN}✅ Flask API kaldırıldı${NC}"

# ELK Stack'i tamamen kaldır (volume'lar dahil)
echo -e "${YELLOW}[3/4] ELK Stack kaldırılıyor (veriler dahil)...${NC}"
cd "$PROJECT_DIR/docker/elk"
$COMPOSE_CMD down -v --remove-orphans
echo -e "${GREEN}✅ ELK Stack kaldırıldı${NC}"

# Network'ü temizle
echo -e "${YELLOW}[4/4] Docker network'ü temizleniyor...${NC}"
docker network rm secustack_network 2>/dev/null || true
echo -e "${GREEN}✅ Network temizlendi${NC}"

cd "$PROJECT_DIR"

# Log dosyalarını temizle
echo ""
echo -e "${YELLOW}Log dosyaları temizleniyor...${NC}"
rm -rf logs/nginx/*.log 2>/dev/null || true
rm -rf logs/osquery/*.log 2>/dev/null || true
echo -e "${GREEN}✅ Loglar temizlendi${NC}"

# Build cache'ini temizle (opsiyonel)
echo ""
echo -e "${YELLOW}Docker build cache'i temizleniyor...${NC}"
docker system prune -f 2>/dev/null || true

echo ""
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo -e "${GREEN}✨ Kaldırma İşlemi Tamamlandı!${NC}"
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo ""
echo "📊 Kalan container'lar:"
docker ps -a --format "table {{.Names}}\t{{.Status}}" | grep -E "NAMES|flask|nginx|elastic|logstash|kibana" || echo "   Hiç SecuStack container'ı kalmadı ✓"

echo ""
echo "ℹ️  Tekrar kurmak için:"
echo "   ./scripts/install.sh"
echo ""

