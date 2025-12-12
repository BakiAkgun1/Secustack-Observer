#!/bin/bash

# Tüm Servisleri Durdurma Scripti

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "⏹️  Servisler durduruluyor..."
echo ""

# Proje dizinini bul
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"

# Flask API ve Nginx
echo -e "${YELLOW}Container'lar durduruluyor...${NC}"
docker stop flask-api nginx-proxy 2>/dev/null || true
docker rm flask-api nginx-proxy 2>/dev/null || true

# ELK Stack
echo -e "${YELLOW}ELK Stack durduruluyor...${NC}"
cd "$PROJECT_DIR/docker/elk"
if docker compose version > /dev/null 2>&1; then
    docker compose down 2>/dev/null || true
elif docker-compose version > /dev/null 2>&1; then
    docker-compose down 2>/dev/null || true
fi

echo ""
echo -e "${GREEN}✅ Tüm servisler durduruldu${NC}"
echo ""
echo "🔍 Çalışan container'lar:"
docker ps --format "table {{.Names}}\t{{.Status}}"

