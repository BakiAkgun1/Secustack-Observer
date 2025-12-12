#!/bin/bash

# Tüm Servisleri Başlatma Scripti
# 
# Not: İlk kurulum için ./scripts/install.sh kullanın
# Bu script sadece çalışan servisleri yeniden başlatır

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

echo "🚀 SecuStack Observer - Tüm Servisler Başlatılıyor..."
echo ""

# Proje dizinini bul
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"

cd "$PROJECT_DIR"

# Docker kontrolü
if ! docker ps > /dev/null 2>&1; then
    echo -e "${YELLOW}⚠️  Docker servisi başlatılıyor...${NC}"
    sudo service docker start
    sleep 3
fi

# Docker Compose komutunu belirle
if docker compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker compose"
elif docker-compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker-compose"
else
    echo -e "${RED}❌ Docker Compose bulunamadı!${NC}"
    exit 1
fi

# 1. ELK Stack
echo -e "${YELLOW}[1/3] ELK Stack başlatılıyor...${NC}"
cd "$PROJECT_DIR/docker/elk"
$COMPOSE_CMD up -d

echo "   Elasticsearch hazır bekleniyor..."
sleep 20

# Elasticsearch kontrolü
for i in {1..10}; do
    if curl -s http://localhost:9200 > /dev/null 2>&1; then
        echo -e "${GREEN}✅ ELK Stack hazır${NC}"
        break
    fi
    sleep 3
done

cd "$PROJECT_DIR"

# 2. Flask API
echo ""
echo -e "${YELLOW}[2/3] Flask API başlatılıyor...${NC}"
cd "$PROJECT_DIR/flask-api"

# Önceki container'ı durdur
docker stop flask-api 2>/dev/null || true
docker rm flask-api 2>/dev/null || true

# Build ve run
echo "   Docker image build ediliyor..."
docker build -t flask-api:latest . > /dev/null 2>&1

echo "   Container başlatılıyor..."
docker run -d \
  --name flask-api \
  -p 5000:5000 \
  --network secustack_network \
  flask-api:latest

sleep 5

# Test
echo "   Flask API test ediliyor..."
for i in {1..5}; do
    if curl -s http://localhost:5000/health > /dev/null 2>&1; then
        echo -e "${GREEN}✅ Flask API hazır${NC}"
        break
    fi
    sleep 2
done

# 3. Nginx
echo ""
echo -e "${YELLOW}[3/3] Nginx Proxy başlatılıyor...${NC}"
cd "$PROJECT_DIR"

# Önceki container'ı durdur
docker stop nginx-proxy 2>/dev/null || true
docker rm nginx-proxy 2>/dev/null || true

# Log klasörünü oluştur
mkdir -p logs/nginx

# Run
echo "   Nginx container başlatılıyor..."
docker run -d \
  --name nginx-proxy \
  -p 80:80 \
  -v "$PROJECT_DIR/nginx/nginx.conf:/etc/nginx/nginx.conf:ro" \
  -v "$PROJECT_DIR/logs/nginx:/var/log/nginx" \
  --network secustack_network \
  nginx:alpine

sleep 5

# Test
echo "   Nginx test ediliyor..."
for i in {1..5}; do
    if curl -s http://localhost/health > /dev/null 2>&1; then
        echo -e "${GREEN}✅ Nginx hazır ve Flask API'ye bağlanabiliyor${NC}"
        break
    fi
    if [ $i -eq 5 ]; then
        echo -e "${YELLOW}⚠️  Nginx başlatıldı ama Flask API'ye bağlanamıyor${NC}"
        echo "   Logları kontrol edin: docker logs nginx-proxy"
    fi
    sleep 2
done

# Durum Raporu
echo ""
echo -e "${GREEN}════════════════════════════════════════${NC}"
echo -e "${GREEN}✨ Tüm Servisler Başlatıldı!${NC}"
echo -e "${GREEN}════════════════════════════════════════${NC}"
echo ""
echo "📊 Çalışan Container'lar:"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep -E "NAMES|flask|nginx|elastic|logstash|kibana"

echo ""
echo "🌐 Erişim URL'leri:"
echo "   - Kibana:        http://localhost:5601"
echo "   - Elasticsearch: http://localhost:9200"
echo "   - Nginx/API:     http://localhost"
echo "   - Flask API:     http://localhost:5000"
echo ""
echo "🧪 Test Komutları:"
echo "   curl http://localhost/health"
echo "   curl http://localhost/login -X POST -H 'Content-Type: application/json' -d '{\"username\":\"test\",\"password\":\"test\"}'"
echo ""
echo "📝 Logları izlemek için:"
echo "   docker logs -f flask-api"
echo "   docker logs -f nginx-proxy"
echo "   cd docker/elk && docker compose logs -f"
echo ""
echo "⏹️  Tüm servisleri durdurmak için:"
echo "   ./scripts/stop-all.sh"

