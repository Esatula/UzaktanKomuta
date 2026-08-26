# Uzaktan Komuta Sistemi

Telefonu kullanarak PC'nizi uzaktan kontrol etmenizi sağlayan sistem.

## Klasör Yapısı

```
Uzaktan Komuta Sistemi/
├── server/               ← Python WebSocket Sunucu
│   ├── server.py         ← Ana sunucu kodu
│   ├── requirements.txt  ← Python bağımlılıkları
│   └── baslat.bat        ← Tek tıkla başlat (Windows)
├── remote_control_client/ ← Flutter Mobil Uygulama
│   └── lib/
│       ├── main.dart
│       └── screens/
│           ├── connect_screen.dart   ← Bağlantı ekranı
│           └── remote_screen.dart   ← Kontrol ekranı
└── staj_raporu_notlari.txt
```

## Hızlı Başlangıç

### PC (Sunucu)
1. `server/baslat.bat` dosyasına çift tıklayın.
2. Konsolda görünen **6 haneli PIN**'i not edin.
3. Konsolda `Sunucu Adresi` yazan IP'yi not edin.

### Telefon (İstemci)
1. Uygulama açılır, IP ve Port girilir.
2. PIN girilip **Bağlan** butonuna basılır.
3. PC ekranı gerçek zamanlı olarak görünür.
4. Ekrana dokunarak, sürükleyerek kontrol edilir.

## Kontrol Hareketleri

| Hareket | İşlev |
|---|---|
| Tek dokunuş | Sol tıklama |
| Çift dokunuş | Çift tıklama |
| Uzun basma | Sağ tıklama |
| Sürükleme (pan) | Fare hareketi |
| İki parmakla kaydırma | Scroll yukarı/aşağı |
| Klavye butonu → Yaz | Metin girişi |

## Teknik Detaylar

- **Protokol**: WebSocket (TCP üzeri, sürekli açık tünel)
- **Görüntü Formatı**: JPEG (%65 kalite, ~30 FPS)
- **Güvenlik**: PIN tabanlı kimlik doğrulama
- **Koordinat Dönüşümü**: 0.0-1.0 normalize oranlar (telefon → PC mapping)
