#!/bin/bash

# SecuStack Observer - Temizlik Scripti
# Container'ları durdurur ama verileri korur

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo -e "${YELLOW}🧹 SecuStack Observer - Temizlik Başlatılıyor...${NC}"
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
echo -e "${YELLOW}[1/3] Nginx container'ı durduruluyor...${NC}"
docker stop nginx-proxy 2>/dev/null || true
docker rm nginx-proxy 2>/dev/null || true
echo -e "${GREEN}✅ Nginx temizlendi${NC}"

# Flask API container'ını durdur ve sil
echo -e "${YELLOW}[2/3] Flask API container'ı durduruluyor...${NC}"
docker stop flask-api 2>/dev/null || true
docker rm flask-api 2>/dev/null || true
echo -e "${GREEN}✅ Flask API temizlendi${NC}"

# ELK Stack'i durdur (verileri korur)
echo -e "${YELLOW}[3/3] ELK Stack durduruluyor...${NC}"
cd "$PROJECT_DIR/docker/elk"
$COMPOSE_CMD down
echo -e "${GREEN}✅ ELK Stack durduruldu${NC}"

cd "$PROJECT_DIR"

echo ""
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo -e "${GREEN}✨ Temizlik Tamamlandı!${NC}"
echo -e "${GREEN}══════════════════════════════════════${NC}"
echo ""
echo "📊 Mevcut durum:"
docker ps -a --format "table {{.Names}}\t{{.Status}}" | grep -E "NAMES|flask|nginx|elastic|logstash|kibana" || echo "   Hiç container çalışmıyor"

echo ""
echo "ℹ️  Not: Veriler korundu. Servisleri tekrar başlatmak için:"
echo "   ./scripts/start-all.sh"
echo ""

