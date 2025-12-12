#!/bin/bash

# SecuStack Observer - Tam Kurulum Scripti
# Bu script tüm servisleri (ELK, Flask API, Nginx) kurar ve başlatır

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}"
echo "╔══════════════════════════════════════════════════════╗"
echo "║     SecuStack Observer - Tam Kurulum Scripti        ║"
echo "╚══════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo ""

# Proje dizinini bul
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"

cd "$PROJECT_DIR"

# Docker kontrolü
echo -e "${YELLOW}[1/6] Docker kontrolü...${NC}"
if ! command -v docker &> /dev/null; then
    echo -e "${RED}❌ Docker bulunamadı! Lütfen Docker'ı kurun.${NC}"
    exit 1
fi

if ! docker ps > /dev/null 2>&1; then
    echo -e "${YELLOW}⚠️  Docker servisi başlatılıyor...${NC}"
    sudo service docker start 2>/dev/null || true
    sleep 3
fi

# Docker Compose kontrolü
if docker compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker compose"
elif docker-compose version > /dev/null 2>&1; then
    COMPOSE_CMD="docker-compose"
else
    echo -e "${RED}❌ Docker Compose bulunamadı!${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Docker hazır${NC}"
echo ""

# Python kontrolü
echo -e "${YELLOW}[2/6] Python kontrolü...${NC}"
if ! command -v python3 &> /dev/null; then
    echo -e "${RED}❌ Python3 bulunamadı!${NC}"
    exit 1
fi

# Python paketlerini kur
if [ -f "python-scripts/requirements.txt" ]; then
    pip3 install --user -q -r python-scripts/requirements.txt 2>/dev/null || true
fi
echo -e "${GREEN}✅ Python hazır${NC}"
echo ""

# Klasör yapısını oluştur
echo -e "${YELLOW}[3/6] Klasör yapısı oluşturuluyor...${NC}"
mkdir -p logs/nginx logs/osquery data/test-data
chmod -R 755 logs/
echo -e "${GREEN}✅ Klasörler hazır${NC}"
echo ""

# ELK Stack
echo -e "${YELLOW}[4/7] ELK Stack başlatılıyor...${NC}"
cd "$PROJECT_DIR/docker/elk"

# Önceki container'ları durdur
$COMPOSE_CMD down 2>/dev/null || true

# ELK Stack'i başlat
$COMPOSE_CMD up -d

echo -e "${YELLOW}   ELK Stack başlatılıyor, lütfen bekleyin (1-2 dakika)...${NC}"
sleep 30

# Elasticsearch kontrolü
for i in {1..20}; do
    if curl -s http://localhost:9200 > /dev/null 2>&1; then
        echo -e "${GREEN}✅ Elasticsearch hazır${NC}"
        break
    fi
    echo "   Elasticsearch bekleniyor... ($i/20)"
    sleep 5
done

cd "$PROJECT_DIR"
echo ""

# Flask API
echo -e "${YELLOW}[5/7] Flask API başlatılıyor...${NC}"
cd "$PROJECT_DIR/flask-api"

# Önceki container'ı durdur
docker stop flask-api 2>/dev/null || true
docker rm flask-api 2>/dev/null || true

# Build ve run
echo "   Docker image build ediliyor..."
if docker build -t flask-api:latest . > /tmp/flask-build.log 2>&1; then
    echo "   ✅ Build başarılı"
else
    echo -e "${RED}❌ Flask API build hatası!${NC}"
    echo ""
    echo "Build log son satırları:"
    tail -30 /tmp/flask-build.log
    echo ""
    echo "💡 Sorun giderme:"
    echo "   1. flask-api/Dockerfile dosyasını kontrol edin"
    echo "   2. flask-api/requirements.txt dosyasını kontrol edin"
    echo "   3. Manuel build deneyin: cd flask-api && docker build -t flask-api ."
    rm -f /tmp/flask-build.log
    exit 1
fi
rm -f /tmp/flask-build.log

echo "   Container başlatılıyor..."
if ! docker run -d \
  --name flask-api \
  -p 5000:5000 \
  --network secustack_network \
  flask-api:latest; then
    echo -e "${RED}❌ Flask API container başlatılamadı!${NC}"
    exit 1
fi

sleep 10

# Flask API kontrolü
echo "   Flask API test ediliyor..."
for i in {1..10}; do
    if curl -s http://localhost:5000/health > /dev/null 2>&1; then
        echo -e "${GREEN}✅ Flask API hazır${NC}"
        curl -s http://localhost:5000/health | head -1
        break
    fi
    if [ $i -eq 10 ]; then
        echo -e "${YELLOW}⚠️  Flask API başlatıldı ama henüz yanıt vermiyor (logları kontrol edin)${NC}"
        docker logs flask-api | tail -5
    else
        echo "   Bekleniyor... ($i/10)"
        sleep 2
    fi
done

cd "$PROJECT_DIR"
echo ""

# Nginx
echo -e "${YELLOW}[6/7] Nginx Reverse Proxy başlatılıyor...${NC}"

# Önceki container'ı durdur
docker stop nginx-proxy 2>/dev/null || true
docker rm nginx-proxy 2>/dev/null || true

# Flask API'nin network'ünü kontrol et
NETWORK_NAME="secustack_network"
if ! docker network ls | grep -q "$NETWORK_NAME"; then
    echo -e "${RED}❌ SecuStack network bulunamadı!${NC}"
    exit 1
fi

# Flask API'yi network'e bağla (eğer değilse)
docker network connect "$NETWORK_NAME" flask-api 2>/dev/null || true

# Flask API'nin network'te olduğundan emin ol
echo "   Flask API network bağlantısı kontrol ediliyor..."
FLASK_NETWORKS=$(docker inspect flask-api --format='{{range $key, $value := .NetworkSettings.Networks}}{{$key}} {{end}}' 2>/dev/null || echo "")
if ! echo "$FLASK_NETWORKS" | grep -q "$NETWORK_NAME"; then
    echo "   Flask API'yi network'e bağlıyoruz..."
    docker network connect "$NETWORK_NAME" flask-api
    sleep 2
fi

# Log klasörünü oluştur
mkdir -p logs/nginx
chmod -R 755 logs/

# Nginx konfigürasyonunu kontrol et
if [ ! -f "$PROJECT_DIR/nginx/nginx.conf" ]; then
    echo -e "${RED}❌ nginx/nginx.conf dosyası bulunamadı!${NC}"
    exit 1
fi

# Flask API'nin hazır olduğundan emin ol (Nginx başlatmadan önce)
echo "   Flask API hazır bekleniyor..."
for i in {1..15}; do
    if curl -s http://localhost:5000/health > /dev/null 2>&1; then
        echo -e "${GREEN}✅ Flask API hazır${NC}"
        break
    fi
    if [ $i -eq 15 ]; then
        echo -e "${YELLOW}⚠️  Flask API henüz hazır değil ama devam ediliyor...${NC}"
    else
        sleep 2
    fi
done

# Nginx'i başlat
echo "   Nginx container başlatılıyor..."
docker run -d \
  --name nginx-proxy \
  -p 80:80 \
  -v "$PROJECT_DIR/nginx/nginx.conf:/etc/nginx/nginx.conf:ro" \
  -v "$PROJECT_DIR/logs/nginx:/var/log/nginx" \
  --network "$NETWORK_NAME" \
  nginx:alpine

sleep 8

# Nginx kontrolü
if docker ps | grep -q nginx-proxy; then
    echo -e "${GREEN}✅ Nginx container başlatıldı${NC}"
    
    # Nginx'in Flask API'ye bağlanabildiğini test et
    echo "   Nginx-Flask bağlantısı test ediliyor..."
    sleep 5
    
    # Nginx üzerinden test
    if curl -s http://localhost/health 2>&1 | grep -q "healthy"; then
        echo -e "${GREEN}✅ Nginx Flask API'ye bağlanabiliyor${NC}"
    else
        echo -e "${YELLOW}⚠️  Nginx başlatıldı ama Flask API'ye bağlanamıyor${NC}"
        echo "   Birkaç saniye daha bekleyip tekrar test edin:"
        echo "   curl http://localhost/health"
        echo ""
        echo "   Nginx logları: docker logs nginx-proxy"
    fi
else
    echo -e "${RED}❌ Nginx başlatılamadı!${NC}"
    docker logs nginx-proxy 2>&1 | tail -10
    exit 1
fi

echo ""

# Son kontrol
echo -e "${YELLOW}[7/7] Final kontrolü yapılıyor...${NC}"

# Container sayısı kontrolü
RUNNING=$(docker ps --format "{{.Names}}" | grep -E "elastic|logstash|kibana|flask|nginx" | wc -l)
EXPECTED=5

if [ "$RUNNING" -eq "$EXPECTED" ]; then
    echo -e "${GREEN}✅ Tüm servisler çalışıyor ($RUNNING/$EXPECTED)${NC}"
else
    echo -e "${YELLOW}⚠️  Bazı servisler eksik ($RUNNING/$EXPECTED)${NC}"
    echo "   Eksik servisleri başlatmak için: ./scripts/fix-missing-services.sh"
fi

echo ""
echo -e "${GREEN}══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✨ Kurulum Tamamlandı!${NC}"
echo -e "${GREEN}══════════════════════════════════════════════════════${NC}"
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
echo "📊 Durum Kontrolü:"
echo "   docker ps"
echo "   cd docker/elk && $COMPOSE_CMD ps"
echo ""
echo "⏹️  Servisleri durdurmak için:"
echo "   ./scripts/stop-all.sh"
echo ""
echo "🔍 Servis durumunu kontrol etmek için:"
echo "   ./scripts/check-status.sh"
echo ""
echo "⚠️  Not: Kibana'nın tamamen hazır olması 1-2 dakika sürebilir."
echo ""
echo "🔧 Sorun mu var? Durum kontrolü için:"
echo "   ./scripts/check-status.sh"
echo ""

