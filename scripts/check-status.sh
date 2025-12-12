#!/bin/bash

# SecuStack Observer - Servis Durum Kontrol Scripti
# Tüm servislerin durumunu kontrol eder ve test eder

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}"
echo "╔══════════════════════════════════════════════════════╗"
echo "║     SecuStack Observer - Durum Kontrolü              ║"
echo "╚══════════════════════════════════════════════════════╝"
echo -e "${NC}"
echo ""

# Container durumları
echo -e "${YELLOW}[1] Container Durumları:${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}" | grep -E "NAMES|elastic|logstash|kibana|flask|nginx" || echo -e "${RED}❌ Hiç container çalışmıyor${NC}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""

# Elasticsearch
echo -e "${YELLOW}[2] Elasticsearch Testi:${NC}"
if curl -s http://localhost:9200 > /dev/null 2>&1; then
    echo -e "${GREEN}✅ Elasticsearch çalışıyor${NC}"
    curl -s http://localhost:9200 | head -5
else
    echo -e "${RED}❌ Elasticsearch erişilemiyor${NC}"
fi
echo ""

# Kibana
echo -e "${YELLOW}[3] Kibana Testi:${NC}"
if curl -s -I http://localhost:5601 | head -1 | grep -q "200\|302"; then
    echo -e "${GREEN}✅ Kibana erişilebilir${NC}"
    echo "   Tarayıcıda açın: http://localhost:5601"
else
    echo -e "${YELLOW}⚠️  Kibana henüz hazır olmayabilir (1-2 dakika bekleyin)${NC}"
fi
echo ""

# Flask API
echo -e "${YELLOW}[4] Flask API Testi:${NC}"
if docker ps | grep -q flask-api; then
    RESPONSE=$(curl -s http://localhost:5000/health 2>&1)
    if echo "$RESPONSE" | grep -q "healthy"; then
        echo -e "${GREEN}✅ Flask API çalışıyor${NC}"
        echo "$RESPONSE"
    else
        echo -e "${YELLOW}⚠️  Flask API container çalışıyor ama yanıt vermiyor${NC}"
        echo "   Container durumu: $(docker ps | grep flask-api | awk '{print $7}')"
        echo "   Birkaç saniye daha bekleyin veya logları kontrol edin:"
        echo "   docker logs flask-api"
    fi
else
    echo -e "${RED}❌ Flask API container çalışmıyor${NC}"
    echo "   Başlatmak için: ./scripts/fix-missing-services.sh"
fi
echo ""

# Nginx
echo -e "${YELLOW}[5] Nginx Proxy Testi:${NC}"
NGINX_RESPONSE=$(curl -s http://localhost/health 2>&1)
if echo "$NGINX_RESPONSE" | grep -q "healthy"; then
    echo -e "${GREEN}✅ Nginx çalışıyor ve Flask API'ye bağlanabiliyor${NC}"
    echo "$NGINX_RESPONSE"
else
    echo -e "${YELLOW}⚠️  Nginx çalışıyor ama Flask API'ye bağlanamıyor olabilir${NC}"
    echo "   Yanıt: $NGINX_RESPONSE"
    echo ""
    echo "   💡 Düzeltmek için:"
    echo "      ./scripts/fix-nginx-upstream.sh"
    echo "      ./scripts/start-nginx-only.sh"
fi
echo ""

# Login endpoint testi
echo -e "${YELLOW}[6] Login Endpoint Testi:${NC}"
LOGIN_RESPONSE=$(curl -s -X POST http://localhost/login \
  -H "Content-Type: application/json" \
  -d '{"username":"test","password":"test"}' 2>&1)

if echo "$LOGIN_RESPONSE" | grep -qE "Login|error|successful"; then
    echo -e "${GREEN}✅ Login endpoint çalışıyor${NC}"
    echo "$LOGIN_RESPONSE" | head -3
else
    echo -e "${YELLOW}⚠️  Login endpoint yanıt vermiyor${NC}"
fi
echo ""

# Log dosyaları
echo -e "${YELLOW}[7] Log Dosyaları:${NC}"
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "$SCRIPT_DIR/.." && pwd )"

if [ -f "$PROJECT_DIR/logs/nginx/access.log" ]; then
    LOG_COUNT=$(wc -l < "$PROJECT_DIR/logs/nginx/access.log" 2>/dev/null || echo "0")
    echo -e "${GREEN}✅ Nginx access.log mevcut ($LOG_COUNT satır)${NC}"
else
    echo -e "${YELLOW}⚠️  Nginx log dosyası henüz oluşturulmamış${NC}"
fi
echo ""

# Özet
echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${BLUE}📊 Özet:${NC}"
echo ""

# Çalışan container sayısı
RUNNING=$(docker ps --format "{{.Names}}" | grep -E "elastic|logstash|kibana|flask|nginx" | wc -l)
EXPECTED=5

if [ "$RUNNING" -eq "$EXPECTED" ]; then
    echo -e "${GREEN}✅ Tüm servisler çalışıyor ($RUNNING/$EXPECTED)${NC}"
elif [ "$RUNNING" -gt 0 ]; then
    echo -e "${YELLOW}⚠️  Bazı servisler çalışıyor ($RUNNING/$EXPECTED)${NC}"
    echo ""
    echo "Eksik servisleri başlatmak için:"
    echo "  ./scripts/fix-missing-services.sh"
else
    echo -e "${RED}❌ Hiç servis çalışmıyor${NC}"
fi

echo ""
echo "🌐 Erişim URL'leri:"
echo "   - Kibana:        http://localhost:5601"
echo "   - Elasticsearch: http://localhost:9200"
echo "   - Nginx/API:     http://localhost"
echo "   - Flask API:     http://localhost:5000"
echo ""

if [ "$RUNNING" -eq "$EXPECTED" ]; then
    echo -e "${GREEN}✨ Kurulum başarılı! Sonraki adımlar için POST_INSTALL_CHECKLIST.md dosyasına bakın.${NC}"
else
    echo -e "${YELLOW}⚠️  Bazı servisler eksik. Logları kontrol edin:${NC}"
    echo "   cd docker/elk && docker-compose logs"
    echo "   docker logs flask-api"
    echo "   docker logs nginx-proxy"
fi

echo ""

