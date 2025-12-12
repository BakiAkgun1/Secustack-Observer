#!/usr/bin/env python3
"""
Trafik Anomali Tespit Scripti
Nginx access log'larını analiz ederek anormal trafik desenlerini tespit eder.
"""

import re
import json
import sys
from collections import defaultdict
from datetime import datetime, timedelta
from pathlib import Path

class TrafficAnomalyDetector:
    def __init__(self, threshold_requests_per_minute=100):
        self.threshold = threshold_requests_per_minute
        # Nginx log pattern (JSON ve standard format için)
        self.log_pattern = re.compile(
            r'(?P<ip>\d+\.\d+\.\d+\.\d+)\s+-\s+-\s+\[(?P<timestamp>.*?)\]\s+'
            r'"(?P<method>\w+)\s+(?P<path>.*?)(?:\s+HTTP/.*?)?"\s+'
            r'(?P<status>\d+)\s+(?P<bytes>\d+)'
        )
    
    def parse_nginx_log(self, log_file):
        """Nginx access log'unu parse eder"""
        requests = []
        
        try:
            with open(log_file, 'r', encoding='utf-8', errors='ignore') as f:
                for line_num, line in enumerate(f, 1):
                    line = line.strip()
                    if not line:
                        continue
                    
                    # JSON format kontrolü
                    if line.startswith('{'):
                        try:
                            data = json.loads(line)
                            requests.append({
                                'ip': data.get('remote_addr', ''),
                                'timestamp': data.get('time_local', ''),
                                'method': data.get('request', '').split()[0] if data.get('request') else '',
                                'path': data.get('request', '').split()[1] if len(data.get('request', '').split()) > 1 else '',
                                'status': int(data.get('status', 0)),
                                'bytes': int(data.get('body_bytes_sent', 0))
                            })
                        except json.JSONDecodeError:
                            continue
                    else:
                        # Standard log format
                        match = self.log_pattern.match(line)
                        if match:
                            requests.append({
                                'ip': match.group('ip'),
                                'timestamp': match.group('timestamp'),
                                'method': match.group('method'),
                                'path': match.group('path'),
                                'status': int(match.group('status')),
                                'bytes': int(match.group('bytes'))
                            })
        except FileNotFoundError:
            print(f"❌ Log dosyası bulunamadı: {log_file}", file=sys.stderr)
        except Exception as e:
            print(f"❌ Log parse hatası: {e}", file=sys.stderr)
        
        return requests
    
    def detect_anomalies(self, requests):
        """Anormal trafik tespiti yapar"""
        anomalies = []
        
        if not requests:
            return anomalies
        
        # IP bazında istek sayısını hesapla (1 dakikalık pencereler)
        ip_requests = defaultdict(lambda: defaultdict(int))
        ip_paths = defaultdict(set)
        
        for req in requests:
            try:
                # Timestamp'i parse et
                ts_str = req['timestamp'].split()[0] if ' ' in req['timestamp'] else req['timestamp']
                # Tarih ve saat bilgisini al (YYYY-MM-DD HH:MM formatı için)
                if ':' in ts_str:
                    minute_key = ts_str[:16] if len(ts_str) >= 16 else ts_str[:13]
                else:
                    # Sadece tarih varsa
                    minute_key = ts_str
                
                ip = req['ip']
                ip_requests[ip][minute_key] += 1
                if req.get('path'):
                    ip_paths[ip].add(req['path'])
            except Exception:
                continue
        
        # Threshold'u aşan IP'leri tespit et (High Traffic)
        for ip, minute_counts in ip_requests.items():
            total_requests = sum(minute_counts.values())
            max_per_minute = max(minute_counts.values()) if minute_counts else 0
            
            if max_per_minute > self.threshold:
                anomalies.append({
                    'type': 'HIGH_TRAFFIC',
                    'ip': ip,
                    'max_requests_per_minute': max_per_minute,
                    'total_requests': total_requests,
                    'threshold': self.threshold,
                    'unique_paths_accessed': len(ip_paths.get(ip, set())),
                    'severity': 'CRITICAL',
                    'timestamp': datetime.now().isoformat()
                })
        
        # 4xx/5xx hata oranı yüksek IP'leri tespit et
        error_ips = defaultdict(lambda: {'total': 0, 'errors': 0, 'paths': set()})
        for req in requests:
            ip = req.get('ip', '')
            if ip:
                error_ips[ip]['total'] += 1
                error_ips[ip]['paths'].add(req.get('path', ''))
                if req.get('status', 0) >= 400:
                    error_ips[ip]['errors'] += 1
        
        for ip, stats in error_ips.items():
            if stats['total'] > 10:  # En az 10 istek
                error_rate = (stats['errors'] / stats['total']) * 100
                if error_rate > 50:  # %50'den fazla hata
                    anomalies.append({
                        'type': 'HIGH_ERROR_RATE',
                        'ip': ip,
                        'error_rate': round(error_rate, 2),
                        'total_requests': stats['total'],
                        'error_requests': stats['errors'],
                        'unique_paths': len(stats['paths']),
                        'severity': 'HIGH',
                        'timestamp': datetime.now().isoformat()
                    })
        
        # Şüpheli path'lere erişim (örnek: /admin, /login gibi)
        suspicious_paths = ['/admin', '/login', '/api/users', '/.env', '/config']
        suspicious_access = defaultdict(lambda: {'count': 0, 'paths': set()})
        
        for req in requests:
            path = req.get('path', '').lower()
            for suspicious in suspicious_paths:
                if suspicious in path:
                    ip = req.get('ip', '')
                    suspicious_access[ip]['count'] += 1
                    suspicious_access[ip]['paths'].add(path)
        
        for ip, stats in suspicious_access.items():
            if stats['count'] > 5:  # 5'ten fazla şüpheli erişim
                anomalies.append({
                    'type': 'SUSPICIOUS_PATH_ACCESS',
                    'ip': ip,
                    'access_count': stats['count'],
                    'paths': list(stats['paths']),
                    'severity': 'MEDIUM',
                    'timestamp': datetime.now().isoformat()
                })
        
        return anomalies
    
    def analyze_and_report(self, log_file, output_file='anomaly_report.json'):
        """Log dosyasını analiz edip rapor oluşturur"""
        print(f"📊 Nginx log analiz ediliyor: {log_file}")
        
        requests = self.parse_nginx_log(log_file)
        print(f"✅ {len(requests)} istek parse edildi")
        
        if not requests:
            print("⚠️  Log dosyasında istek bulunamadı")
            return None
        
        anomalies = self.detect_anomalies(requests)
        
        report = {
            'analysis_timestamp': datetime.now().isoformat(),
            'log_file': str(log_file),
            'total_requests': len(requests),
            'unique_ips': len(set(r.get('ip', '') for r in requests)),
            'anomalies_detected': len(anomalies),
            'threshold_requests_per_minute': self.threshold,
            'anomalies': anomalies
        }
        
        output_path = Path(output_file)
        with open(output_path, 'w', encoding='utf-8') as f:
            json.dump(report, f, indent=2, ensure_ascii=False)
        
        if anomalies:
            print(f"\n⚠️  {len(anomalies)} anomali tespit edildi!\n")
            
            by_type = defaultdict(list)
            for anomaly in anomalies:
                by_type[anomaly['type']].append(anomaly)
            
            for anomaly_type, items in by_type.items():
                print(f"  {anomaly_type}: {len(items)} olay")
                for item in items[:3]:  # İlk 3'ünü göster
                    if anomaly_type == 'HIGH_TRAFFIC':
                        print(f"    - IP: {item['ip']} - {item['max_requests_per_minute']} req/min (Threshold: {item['threshold']})")
                    elif anomaly_type == 'HIGH_ERROR_RATE':
                        print(f"    - IP: {item['ip']} - %{item['error_rate']} error rate ({item['error_requests']}/{item['total_requests']})")
                    elif anomaly_type == 'SUSPICIOUS_PATH_ACCESS':
                        print(f"    - IP: {item['ip']} - {item['access_count']} şüpheli erişim: {', '.join(item['paths'][:3])}")
        else:
            print("\n✅ Anomali bulunamadı.")
        
        print(f"\n📄 Detaylı rapor oluşturuldu: {output_file}")
        return report

def main():
    # Varsayılan log dosyası
    log_file = 'logs/nginx/access.log'
    threshold = 100
    
    if len(sys.argv) > 1:
        log_file = sys.argv[1]
    if len(sys.argv) > 2:
        threshold = int(sys.argv[2])
    
    detector = TrafficAnomalyDetector(threshold_requests_per_minute=threshold)
    
    if not Path(log_file).exists():
        print(f"❌ Log dosyası bulunamadı: {log_file}")
        print("💡 Kullanım: python traffic_analyzer.py [log_file] [threshold]")
        sys.exit(1)
    
    detector.analyze_and_report(log_file)

if __name__ == '__main__':
    main()

