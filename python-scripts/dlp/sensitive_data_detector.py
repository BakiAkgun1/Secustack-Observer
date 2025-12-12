#!/usr/bin/env python3
"""
DLP (Data Loss Prevention) - Hassas Veri Tespit Scripti
Bu script belirtilen klasörlerdeki dosyaları tarayarak hassas veri tespit eder.
"""

import re
import os
import json
import sys
from datetime import datetime
from pathlib import Path

class DLPDetector:
    def __init__(self):
        # Hassas veri pattern'leri
        self.patterns = {
            'tc_no': {
                'regex': r'\b[0-9]{11}\b',
                'description': 'TC Kimlik Numarası (11 haneli)',
                'severity': 'HIGH'
            },
            'credit_card': {
                'regex': r'\b[0-9]{4}[\s-]?[0-9]{4}[\s-]?[0-9]{4}[\s-]?[0-9]{4}\b',
                'description': 'Kredi Kartı Numarası',
                'severity': 'CRITICAL'
            },
            'iban': {
                'regex': r'\bTR[0-9]{2}[0-9A-Z]{4}[0-9]{1}[0-9A-Z]{1}[0-9]{15}\b',
                'description': 'IBAN (Türkiye)',
                'severity': 'HIGH'
            },
            'email': {
                'regex': r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',
                'description': 'E-posta Adresi',
                'severity': 'MEDIUM'
            },
            'phone': {
                'regex': r'\b(\+90|0)?[5][0-9]{9}\b',
                'description': 'Türk Cep Telefonu Numarası',
                'severity': 'MEDIUM'
            },
            'password': {
                'regex': r'\bpassword["\']?\s*[:=]\s*["\']?([^"\'\s]{8,})["\']?',
                'description': 'Şifre (password field)',
                'severity': 'CRITICAL'
            }
        }
    
    def scan_file(self, file_path):
        """Dosyayı tarar ve hassas veri bulursa rapor eder"""
        alerts = []
        try:
            with open(file_path, 'r', encoding='utf-8', errors='ignore') as f:
                content = f.read()
                line_number = 0
                
                for line in content.split('\n'):
                    line_number += 1
                    for pattern_name, pattern_info in self.patterns.items():
                        matches = re.finditer(pattern_info['regex'], line, re.IGNORECASE)
                        for match in matches:
                            # Basit false positive kontrolü (örnek: 11 haneli ama TC değil)
                            matched_text = match.group()
                            if pattern_name == 'tc_no' and len(matched_text) == 11:
                                # İlk hane 0 olamaz
                                if matched_text[0] == '0':
                                    continue
                            
                            alerts.append({
                                'file': str(file_path),
                                'line': line_number,
                                'type': pattern_name,
                                'description': pattern_info['description'],
                                'matched': matched_text[:50],  # İlk 50 karakter
                                'severity': pattern_info['severity'],
                                'timestamp': datetime.now().isoformat()
                            })
        except Exception as e:
            print(f"❌ Error scanning {file_path}: {e}", file=sys.stderr)
        
        return alerts
    
    def scan_directory(self, directory_path):
        """Klasördeki tüm dosyaları tarar"""
        all_alerts = []
        path = Path(directory_path)
        
        if not path.exists():
            print(f"⚠️  Klasör bulunamadı: {directory_path}")
            return all_alerts
        
        # Sadece text dosyalarını tara
        text_extensions = {'.txt', '.log', '.csv', '.json', '.xml', '.yaml', '.yml', '.py', '.js', '.ts', '.md', '.conf', '.config'}
        
        scanned_files = 0
        for file_path in path.rglob('*'):
            if file_path.is_file() and (file_path.suffix in text_extensions or file_path.suffix == ''):
                scanned_files += 1
                alerts = self.scan_file(file_path)
                all_alerts.extend(alerts)
        
        print(f"📁 {scanned_files} dosya tarandı")
        return all_alerts
    
    def generate_report(self, alerts, output_file='dlp_report.json'):
        """DLP raporu oluşturur"""
        report = {
            'scan_timestamp': datetime.now().isoformat(),
            'total_alerts': len(alerts),
            'severity_summary': {
                'CRITICAL': len([a for a in alerts if a['severity'] == 'CRITICAL']),
                'HIGH': len([a for a in alerts if a['severity'] == 'HIGH']),
                'MEDIUM': len([a for a in alerts if a['severity'] == 'MEDIUM']),
                'LOW': len([a for a in alerts if a['severity'] == 'LOW'])
            },
            'alerts': alerts
        }
        
        output_path = Path(output_file)
        with open(output_path, 'w', encoding='utf-8') as f:
            json.dump(report, f, indent=2, ensure_ascii=False)
        
        return report

def main():
    detector = DLPDetector()
    
    # Varsayılan tarama klasörü
    scan_directory = 'data/test-data'
    
    if len(sys.argv) > 1:
        scan_directory = sys.argv[1]
    
    print(f"🔍 DLP taraması başlatılıyor: {scan_directory}\n")
    
    alerts = detector.scan_directory(scan_directory)
    
    if alerts:
        print(f"\n⚠️  {len(alerts)} DLP uyarısı bulundu!\n")
        
        # Severity'ye göre grupla
        by_severity = {}
        for alert in alerts:
            sev = alert['severity']
            if sev not in by_severity:
                by_severity[sev] = []
            by_severity[sev].append(alert)
        
        # Severity sırasına göre göster
        for severity in ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW']:
            if severity in by_severity:
                print(f"  {severity}: {len(by_severity[severity])} uyarı")
                for alert in by_severity[severity][:5]:  # İlk 5'ini göster
                    print(f"    - [{alert['type']}] {alert['matched'][:30]}... ({alert['file']}:{alert['line']})")
                if len(by_severity[severity]) > 5:
                    print(f"    ... ve {len(by_severity[severity]) - 5} tane daha")
        
        report = detector.generate_report(alerts)
        print(f"\n📄 Detaylı rapor oluşturuldu: dlp_report.json")
    else:
        print("\n✅ Hassas veri bulunamadı.")
        # Yine de boş rapor oluştur
        detector.generate_report([], 'dlp_report.json')

if __name__ == '__main__':
    main()

