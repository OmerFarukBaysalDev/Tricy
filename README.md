# Tricy

Kişisel alışkanlık takibi, evrim tabanlı motivasyon, yerel Android akıllı alarm yükseltme motoru, bütçe/malzeme onaylı 7 günlük yapay zekâ beslenme & spor koçu ve güvenli web yönetim konsolunu tek çatı altında toplayan tam kapsamlı yaşam asistanı projesi.

## Proje Yapısı

- **`TricyBackend/`** — .NET 8 ASP.NET Core Web API, Entity Framework Core (SQL Server), PBKDF2 + JWT + Refresh Token rotasyonu, RBAC + Denetim Kayıtları (`AuditLogs`), Gemini tabanlı AI Koç motoru ve Obsidian-Emerald Web Yönetim Paneli (`wwwroot/admin/`).
- **`TricyMobil/`** — Flutter (Android/iOS) mobil uygulaması ve yerel Kotlin alarm/bildirim yükseltme motoru (`HabitReminderEngine`, `AlarmRingingService`, `AlarmActivity`).

## Kurulum

### 1. Backend (`TricyBackend`)
1. `TricyBackend/appsettings.example.json` dosyasını `TricyBackend/appsettings.json` olarak kopyalayın.
2. SQL Server bağlantı dizesini, `Jwt:Key`, `AdminSettings:Password` ve `AiSettings:ApiKey` alanlarını doldurun.
3. Çalıştırın:
   ```bash
   cd TricyBackend
   dotnet run
   ```
   Veritabanı şeması ve ilk `SuperAdmin` hesabı başlangıçta otomatik oluşturulur (`DatabaseInitializer`). Yönetim paneline `/admin` adresinden ulaşabilirsiniz.

### 2. Mobil (`TricyMobil`)
```bash
cd TricyMobil
flutter pub get
flutter run
```
Release Android APK derlemek için:
```bash
flutter build apk --release --target-platform android-arm64
```
