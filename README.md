# Köpük Oto Detay

Birinci şahıs bakışla oynanan, gerçek detaycıların iş sırasına ve kurallarına göre araba temizlediğin bir mobil oyun. Godot 4.6 ile yazılıyor; hedef App Store (iOS), test için Android.

> **Durum: ilk oynanabilir sürüm (dış yıkama).** Araba şimdilik koddan üretilen geçici bir model; gerçek 3D model ve grafikler sonraki adımlarda gelecek.

## Bu sürümde neler var

- **3D yıkama alanı** ve kirli bir hatchback (çamur, gri trafik filmi, fren tozlu jantlar).
- **Birinci şahıs eller**: eldivenli eller, basınçlı yıkama tabancası ve köpük tabancası. Tabanca parmağının dokunduğu noktaya döner.
- **Gerçek kir sistemi**: Sürttüğün yerde kir gerçekten silinir; çamur, film, köpük ve ıslaklık ayrı katmanlardır.
- **Su jeti, sıçrayan damlalar, buhar ve çamur parçaları.** Köpük, araba üstünde aşağı doğru yavaşça akar ve beklerken çözdüğü kirle kahverengileşir.
- **İş akışı:** ön yıkama → köpük + bekleme → durulama.
- **İş kuralları ve puan** (ihlalde puan düşer, uyarı çıkar):
  - Önce ön yıkama, sonra köpük
  - Köpük alttan yukarı sıkılır
  - Köpük bekletilir ama kurumaz
  - Ön yıkama ve durulama yukarıdan aşağı yapılır
- **Kamera:** `◀ ▶` ile arabanın etrafında dolaşırsın. "Yükseklik" düğmesi Alçak / Normal / Üstten arasında geçiş yapar; tavan ve alt kısımlar için gerekir.
- Su sesi, tamamlanma ve ceza sesleri (koddan üretiliyor), telefon titreşimi.

## Projeyi açma

1. [Godot 4.6.2](https://godotengine.org/download) (standart sürüm, .NET değil) indir.
2. Bu depoyu bilgisayarına klonla.
3. Godot'da **İçe Aktar** ile depo klasöründeki `project.godot` dosyasını seç.
4. **F5** ile çalıştır. Bilgisayarda fareyle oynanır; sol tık dokunma gibi çalışır.

## Klasör yapısı

| Yol | Ne işe yarar |
|---|---|
| `scenes/main.tscn` | Ana sahne (her şeyi `main.gd` kurar) |
| `scripts/main.gd` | Yıkama alanı, araba, giriş, iş akışı ve kurallar |
| `scripts/dirt_surface.gd` | Kir sistemi (her 3D modelde çalışır) |
| `scripts/car_builder.gd` | Geçici, koddan üretilen araba modeli |
| `scripts/tool_rig.gd` | Eller, tabancalar, jet ve parçacık efektleri |
| `scripts/camera_rig.gd` | Arabanın etrafında dönen kamera |
| `scripts/hud.gd` | Arayüz: adımlar, puan, aletler, ipuçları, kurallar paneli |
| `scripts/job.gd` | İş emri, kurallar, puan (autoload: `Job`) |
| `scripts/sfx.gd` | Koddan üretilen sesler |
| `scripts/dev_autotest.gd` | Geliştirici testi: oyunu kendi kendine oynar |
| `shaders/` | Boya + kir, jant, su jeti ve zemin shader'ları |
| `codemagic.yaml` | iOS (TestFlight) ve Android derleme akışları |

## Kir sistemi nasıl çalışıyor

Her temizlenebilir parçanın tek bir kir dokusu vardır. Bu doku modelin **UV2** koordinatlarına oturur ve dört kanaldan oluşur:

- **R:** çamur
- **G:** trafik filmi
- **B:** köpük
- **A:** ıslaklık

Oyun açılırken dokudaki her pikselin modelin üzerindeki 3D konumu bir kez hesaplanır. Fırça (su ya da köpük) o konumlara olan uzaklığa göre etki eder. Bu yüzden:

- Temizlik, UV dikiş yerlerinde taşma yapmaz.
- Arkaya bakan yüzeyler etkilenmez. Örneğin arabanın bir yanını yıkarken öbür yanı temizlenmez.
- **Gerçek bir 3D araba modeli geldiğinde sistem aynen çalışır.** Modelin tek şartı çakışmayan bir UV2'sinin olmasıdır. Godot bunu içe aktarırken "Light Baking: Static Lightmaps" seçeneğiyle üretebilir.

## Geliştirici testi

Oyunu kendi kendine oynatıp her aşamada ekran görüntüsü almak için:

```
godot --path . -- --autotest --shots=/tmp/shots
```

Pencere açmadan (görüntüsüz) sadece akışı doğrulamak için başına `--headless` ekle.

## Codemagic ile iOS derlemesi (Mac gerekmez)

Godot ücretsiz ve açık kaynak olduğu için lisans etkinleştirme gerekmez. iOS dışa aktarımı Codemagic'in Mac makinesinde yapılır.

**Bir kerelik hazırlık:**

1. **Apple Developer Program** üyeliği (yıllık ücretli).
2. **App Store Connect**'te uygulamayı oluştur. Paket kimliği (Bundle ID): `com.damlanurkorkmaz.kopukotodetay`. Farklı bir kimlik istersen `codemagic.yaml` ve `export_presets.cfg` dosyalarında da değiştir.
3. App Store Connect > Users and Access > Integrations bölümünden bir **API anahtarı** oluştur (rol: App Manager).
4. **Codemagic**'te:
   - GitHub hesabını bağla ve bu depoyu ekle.
   - Teams > Integrations > Developer Portal kısmına API anahtarını ekle. Adını `Codemagic API Key` yap ya da `codemagic.yaml` içindeki adı değiştir.
   - Code signing identities bölümünde App Store dağıtım sertifikası ve profili oluştur ya da yükle.
5. `codemagic.yaml` içinde `APPLE_TEAM_ID` değerine kendi 10 haneli Team ID'ni yaz.

**Gizli bilgiler (anahtar, şifre, sertifika) bu depoya yazılmaz.** Hepsi Codemagic arayüzüne girilir.

**İş akışları:**

- **`ios-testflight`:** `main` dalına her gönderimde çalışır. Godot ile Xcode projesini çıkarır, imzalar, `.ipa` üretir ve TestFlight'a yükler.
- **`android-test`:** Elle başlatılır. Test için imzalı bir APK üretir. Bunu Android telefona kurup hızlıca deneyebilirsin.

> Bu iki akış henüz Codemagic üzerinde çalıştırılmadı. İlk derlemede hata çıkarsa günlükleri (log) paylaş, birlikte düzeltelim.

## Yol haritası

- [x] Dış yıkama: ön yıkama, köpük + bekleme, durulama ve iş kuralları
- [ ] Jantlar: yakın plan, jant temizleyici, namlu / yüz / bijon fırçaları
- [ ] Kurulama: paneli yakından görme, havluyu serip kendine doğru çekme
- [ ] İç temizlik: çöp ve paspas çıkarma, süpürge, konsol ve direksiyon, parlatıcı
- [ ] Paspas yıkama: silkele, ıslat, köpükle, fırçala, durula, kurut, geri tak
- [ ] Gerçek 3D araba modeli, el ve alet modelleri, gerçek sesler
- [ ] Günlük müşteri akışı, ekonomi ve alet yükseltmeleri
