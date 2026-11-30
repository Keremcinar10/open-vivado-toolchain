# Adım 4 Planı: lint hedefi, temiz klondan uçtan uca doğrulama, elle kontrol listeleri

## Bağlam
Adım 3 bitti (`29b55f5`, CI üç OS'ta yeşil). Projede hâlâ üç eksik var:
1. Verilator `--lint-only` derleyici gerektirmeden çalışıyor (§10'da bulundu), ama bunu kullanan bir hedef yok.
2. README'deki ilk kullanıcı akışı hiç temiz bir klondan denenmedi.
3. VS Code arayüzü ve `flash` elle kontrol gerektiriyor; bunlar için yazılı bir liste yok.

Kapsam kullanıcıyla konuşulan dört maddedir. **Sıra değişikliği:** lint, e2e testinden önce yapılıyor (4a). Böylece temiz klon testi lint dahil son hali doğrular. Kararlaştırıldı: e2e testinde toolchain sıfırdan indirilecek.

Her alt adım şu iş akışıyla ilerler: kod → quick test → `fpga-reviewer` → düzeltme → memory (progress + codemap) → onay → commit `step4X: ...`.

---

### 4a: `<n>_lint` hedefi (Verilator `--lint-only`)
**Dosyalar:** `cmake/FPGATargets.cmake`, `tests/CMakeLists.txt`, yeni `tests/quick/test_lint.cmake`, `.vscode/tasks.json`, `tests/quick/test_vscode.cmake`, `README.md`, `docs/architecture.md` (§3, §4, §9, §10).

- **Yeni iç yardımcı** `_fpga_add_lint(name TOP <m> SOURCES … INCS … DEFS … [TIMING])` (`FPGATargets.cmake`):
  - Komut: `${env} "${FPGA_VERILATOR_EXECUTABLE}" --lint-only ${FPGA_LINT_ARGS} --top-module <m> [--timing] -I… -D… <sources>`.
  - `fpga_env_command()` kullanılır. Bu yol `VERILATOR_ROOT` ve Windows'taki `lib/` PATH'ini zaten ayarlıyor.
  - Artımlı çalışır: `add_custom_command(OUTPUT ${out}/${name}_lint.stamp DEPENDS sources+hdrs)`, ardından `add_custom_target(${name}_lint DEPENDS stamp)`. Değişmeyen tasarım yeniden lint'lenmez.
  - Verilator bulunamazsa configure FATAL vermez. Mevcut `_fpga_failing_target()` ile açıklayıcı bir hata veren hedef oluşturulur. Gerekçe: lint isteğe bağlıdır; Verilator'u olmayan bir SYSTEM kurulumu sim ve synth'i yine kullanabilmeli.
  - Aynı isimde bir `<n>_lint` zaten varsa (aynı adı kullanan sim + bitstream), ikincisi bir uyarıyla atlanır.
- **Çağrıldığı yerler:**
  - `add_verilog_simulation`: TB + RTL + `fpga_sim_wrapper.sv`, top `fpga_sim_wrapper`, `TIMING` açık. Kaynaklar mevcut `_fpga_collect` çıktısından (`C_SOURCES/C_INCS/C_DEFS`) gelir.
  - `add_fpga_bitstream`: yalnız sentezlenen RTL, top `TOP_MODULE`. Asıl değer burada.
  - Her iki fonksiyona yeni seçenek `NO_LINT`.
- **Önbellek değişkeni:** `FPGA_LINT_ARGS` (STRING, varsayılan `-Wall`). Uyarılar fataldir; kullanıcı `-Wno-…` ekleyebilir.
- **Toplu hedef ve testler:**
  - Toplu hedef `lint` mevcut `_fpga_add_to_aggregate` ile eklenir, `NO_AGGREGATE` seçeneğine uyar.
  - CTest `lint.<n>`: etiket `lint`, `RESOURCE_LOCK fpga_build_tree`, `TIMEOUT 120`, `NO_TEST`'e uyar.
  - `ctest --preset ci` filtresiz olduğu için lint testleri CI'da üç OS'ta da otomatik koşar; `ci.yml` değişmez.
- **Repo HDL'i:** tüm TB'ler ve RTL (smoke + basys3_counter) `-Wall` ile temiz olmalı. Uyarı çıkarsa bastırmak yerine HDL düzeltilir (§7: HDL Verilator'da çalışmalı).
- **VS Code:**
  - `tasks.json`'a `FPGA: Lint` görevi eklenir (target `lint`). Mevcut Verilator problem matcher'ı kullanılır.
  - `test_vscode.cmake`: `aggregates` listesine `lint` eklenir.
- **Quick test `quick.lint`** (`test_lint.cmake`, toolchain gerektirmez): `test_toolchain.cmake` desenini izler.
  - Sahte araç yollarıyla (`-DFPGA_*_EXECUTABLE=<cmake>`) atılabilir bir proje configure eder.
  - Doğrular:
    - `<n>_lint` hedefleri ve `lint.<n>` testi var;
    - `NO_LINT` seçeneği hedefi kaldırıyor;
    - Verilator yokken configure başarılı oluyor ve hedef açıklayıcı bir hatayla başarısız oluyor.
- **Doğrulama (yerel, Windows):**
  - `cmake --build --preset default --target lint` → tüm repo HDL'i temiz.
  - `ctest --preset default -L lint` geçer; tasarım değişmediyse ikinci çalıştırma hiçbir şeyi yeniden lint'lemez.
  - Mutasyon kontrolü: geçici olarak bir genişlik uyumsuzluğu eklenir → `lint` başarısız olur → değişiklik geri alınır.
  - `ctest --preset default` (tümü) yeşil.
  - Push sonrası CI üç OS'ta yeşil olmalı. macOS ve Linux'ta Verilator lint'i ilk kez orada koşacak.

### 4b: Temiz klondan uçtan uca doğrulama (Windows)
**Kod değişikliği beklenmiyor.** Yalnız README veya docs'ta bulunan hatalar düzeltilir. Değişiklik yoksa commit yapılmaz; sonuçlar memory'ye ve `architecture.md` §9'a not edilir.

1. `git clone <origin URL> C:\Users\Stajyer\ovt-e2e`. Kısa, boşluksuz bir yol seçildi; tipik bir kullanıcı gibi. Scratchpad'in derin yolu MAX_PATH riskini testin kendisine ekleyeceği için kullanılmaz.
2. README hızlı başlangıcı **harfiyen** izlenir (PowerShell):
   - `scripts\bootstrap.ps1`: sıfırdan indirme. Süre ve disk kullanımı not edilir.
   - `cmake -P cmake/scripts/doctor.cmake`
   - `cmake --preset default`
   - Hedefler sırayla: `sim`, `lint`, `synth`, `schematic`, `bitstream`, `report`.
   - `ctest --preset default` (tümü).
3. Git Bash'te `scripts/bootstrap.sh` tekrar çalıştırılır. Beklenen: idempotent, yeniden indirme yok.
4. README'deki her komut ve çıktı beklentisi gerçek çıktıyla karşılaştırılır. Uyuşmayanlar düzeltilir (commit `step4b: ...`).
5. Bitince klon klasörü silinir. Yaklaşık 4 GB yer açılır; silmeden önce yolu bir kez daha kontrol ederim.

**Test edilmeyecek:** `flash` (kart yok), macOS/Linux temiz klonu (CI kapsıyor).

### 4c: Elle kontrol listeleri (VS Code + flash)
**Dosyalar:** yeni `docs/manual-checks.md`, README'den bağlantı.

- **VS Code bölümü** (sen koşturursun, ben sonuca göre düzeltirim):
  1. Klasörü aç → önerilen 5 eklentinin kurulması istenir.
  2. CMake Tools `default` preset'ini seçer, configure kendiliğinden başlamaz.
  3. `FPGA: Configure`, `FPGA: Simulate` çalışır.
  4. `FPGA: Wave` → `.fst` dosyası Surfer'da açılır.
  5. `FPGA: Lint` → kasıtlı bir hata eklenince Problems panelinde doğru dosya ve satır görünür.
  6. Şematik `.dot` dosyası Graphviz önizlemesinde açılır.
  7. Canlı lint (Icarus), README'deki PATH ayarıyla çalışır.
- **Flash bölümü** (kart bulununca):
  - Zadig (Windows) / udev (Linux) kurulumu.
  - `flash` ve `flash_persist` komutları.
  - basys3_counter için beklenen davranış: LED'ler, 7-segment ve beş butonun her birinin etkisi.
  - README'de "unverified" diye işaretli Zadig adımlarının teyidi.
- VS Code sonuçların gelince bulunan sorunlar 4c içinde düzeltilir. Commit `step4c: ...`.

---

## Kapanış
- Memory güncellenir:
  - progress: Adım 4 durumu; flash açık kalır;
  - codemap: `_fpga_add_lint`, `FPGA_LINT_ARGS`, `NO_LINT`, `lint` toplu hedefi, `test_lint`, `manual-checks.md`.
- Push yalnızca sen söyleyince yapılır. Her push sonrası CI sonucu public API'den kontrol edilir.

## Riskler
- Verilator `-Wall`, TB'lerde (gecikmeler, `$urandom`, kullanılmayan sinyaller) beklenmedik uyarılar verebilir. Çözüm: HDL düzeltmesi. Gerekirse sim lint'i için uyarı politikası ayrı ele alınır ve sana sorulur.
- `--lint-only --timing` birleşimi eski Verilator sürümlerinde sorun çıkarabilir. Paketteki sürümle doğrulanacak.
- Temiz klon testi 4 GB disk ve 10-15 dakika ister.
