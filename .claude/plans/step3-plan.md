# Adım 3 Planı — Örnek tasarım, VS Code, CI, belgeler

## Bağlam
Adım 2 bitti: araç zinciri sağlama, CMake API'si, sim → bitstream akışı.
Adım 3 projeyi kullanıcıya hazır hale getirir:
- gerçek bir Basys 3 örneği,
- VS Code entegrasyonu,
- üç platformda CI,
- kullanıcı belgeleri.

Kaynak: S1 kontrol listesi (memory), `docs/architecture.md` §5, §8, §9.
3a ve 3b bu plan yazılmadan, kontrol listesine göre yapıldı. Aşağıda kayıt olarak özetlendiler.

## Alt adımlar (her biri: kod → quick test → fpga-reviewer → düzeltme → memory → onay → commit)

### 3a — Basys 3 sayaç örneği ✅ `f2395d4` (kayıt)
- **Tasarım:**
  - 16 bit ileri/geri sayaç; değer LED'lerde ve 4 haneli 7-segment ekranda hex olarak görünür.
  - Butonlar: btnC reset, btnU switch'lerden yükle, btnD geri say, btnL duraklat, btnR ×16 hız.
- **Modüller:** `sync2`, `clk_divider`, `up_down_counter`, `hex_to_7seg`, `seg7_mux`, `basys3_counter_top`.
  - Tek saat alanı, `tick` sinyali clock-enable olarak kullanılır.
- **Testbench'ler:** modül başına bir self-checking TB, küçük parametrelerle. Üst TB ilk sırada, yani varsayılan `wave` hedefi.
- **XDC:** 50 IO'nun tamamı, Digilent Basys-3-Master.xdc ile doğrulandı.
- **Ek karar:** `quick.xdc`, tüm XDC'leri araçsız lint'leyen test (pin tablosu dahil).

### 3b — VS Code ✅ `8a9492a` (kayıt)
- **extensions.json:** 5 eklenti, kimlikler Open VSX manifest'lerinden doğrulandı.
- **settings.json:**
  - CMake Tools preset kullanır; `configureOnOpen=false`, çünkü configure büyük bir indirmeyi tetikleyebilir.
  - `*.fst`, `*.vcd`, `*.ghw` → `surfer.waveformViewer`.
  - Linter iverilog, argümanlar `-g2012 -Wall -i`.
  - `verilog.linting.path` yazılmadı: eklenti `${workspaceFolder}` çözmüyor, ayrıca Windows'ta lib/ PATH'te olmalı.
- **tasks.json:** 12 `FPGA: …` görevi, yalnızca cmake/ctest çağırır. Configure'a bağlıdır; HDL hata/uyarı ve Verilator problem matcher'ları içerir.
- **quick.vscode:** görevlerin preset, script ve hedef tutarlılığını kontrol eder.

### 3c — GitHub Actions CI
Dosya: `.github/workflows/ci.yml` (`.github/workflows/.gitkeep` silinir).

- **Tetikleyiciler:** `push` (main), `pull_request`, `workflow_dispatch`.
  - `concurrency` ile aynı ref'te eski koşu iptal edilir.
  - `permissions: contents: read`.
- **Matris** (`fail-fast: false`, `timeout-minutes: 90`): `ubuntu-24.04`, `macos-14` (arm64), `windows-latest`.
  - Üçü de bitstream destekli platformlar (§2.2).
- **Adımlar:**
  1. `actions/checkout@v4`
  2. `cmake --version` (runner'larda CMake ≥ 3.25 hazır; ek kurulum yok, "tek ön koşul CMake" ilkesi korunur)
  3. `actions/cache@v4`: **`.toolchain/downloads`**, anahtar `fpga-dl-${{ runner.os }}-${{ runner.arch }}-${{ hashFiles('cmake/FPGAToolchainVersions.cmake') }}`
  4. Bootstrap: `cmake -P cmake/scripts/bootstrap.cmake`, ortam değişkenleri `FPGA_KEEP_DOWNLOADS=ON`, `FPGA_QUIET_DOWNLOAD=ON`
  5. Configure: `cmake --preset ci -DFPGA_TEST_VERILATOR=<matris>`
  6. Test: `ctest --preset ci` (quick + sim + synth + bitstream)
  7. `actions/upload-artifact@v4`: `.bit` ve `*_report.md`; başarısızlıkta (`if: always()`) ayrıca `*.log`
- **Kontrol listesinden bilinçli sapmalar:**
  - **Önbellek:** `.toolchain/` değil `downloads/` önbelleğe alınıyor. Açılmış araç zinciri işletim sistemi başına yaklaşık 3,7 GB. Üç OS toplamı GitHub'ın 10 GB repo önbellek sınırını aşar ve sürekli silinir. Arşivler OS başına yaklaşık 0,8 GB. Bedeli her koşuda 1-2 dakika arşiv açma.
  - **Workflow preset yerine ayrı configure/test adımları:** matristen `-D` geçilebilir ve loglar adım adım okunur.
- **Verilator (yalnız Linux; runner'da g++/make var):**
  - Yeni seçenek `FPGA_TEST_VERILATOR` (varsayılan OFF), `tests/CMakeLists.txt` içinde. ON olduğunda `sim.smoke_verilator` (blinky TB) ve `sim.counter_top_verilator` (üst TB) Verilator ile de koşar.
  - Çerçeve düzeltmesi: `fpga_compute_env()`, managed `share/verilator` varsa `VERILATOR_ROOT` atar. Windows'ta bunun gerekli olduğu 3b'de bulundu; Linux'ta da güvence olur.
- **quick test `quick.ci`:** `ci.yml`'yi metin olarak kontrol eder (YAML ayrıştırıcı yok):
  - üç OS matriste mi;
  - önbellek anahtarı `FPGAToolchainVersions.cmake` hash'ine bağlı mı;
  - kullanılan preset'ler `CMakePresets.json`'da var mı;
  - CI'da Python/pip/apt/brew kurulum adımı yok mu.
- **Doğrulama:**
  - **Yerel (Windows):** CI'ın Windows komutlarını aynen koşturmak: temiz `build-ci/`, `FPGA_KEEP_DOWNLOADS=ON` ile bootstrap, `cmake --preset ci`, `ctest --preset ci`.
  - **Gerçek CI:** ancak push sonrası görülebilir. `gh` CLI kurulu değil. Sonucu siz GitHub → Actions sekmesinden görürsünüz. İsterseniz izninizle GitHub REST API'sini `curl` ile sorgularım (repo herkese açıksa token gerekmez).
- **Riskler:**
  - Linux/macOS bundle'ları bu makinede hiç koşturulmadı (yalnız SHA256'ları sabitlendi). İlk CI koşusu yeni hatalar gösterebilir; düzeltmeler 3c içinde ek commit'lerle yapılır.
  - Windows runner'da yol uzunluğu.

### 3d — README ve belgeler
- **README:**
  - **VS Code bölümü:** eklentiler, görevler, Surfer ilişkilendirmesi.
  - **Linter PATH notu:**
    - Linux/macOS: kullanıcı ayarında `verilog.linting.path` = `<repo>/.toolchain/oss-cad-suite/bin`.
    - Windows: `bin` ve `lib` PATH'e eklenir.
  - **Flash sürücüleri:** Windows için Zadig (FTDI 0403:6010 interface 0 → WinUSB, geri alma adımlarıyla). Linux için udev kuralı; kural içeriği openFPGALoader'ın kendi kuralından doğrulanacak.
  - **CI rozeti.**
  - **İsteğe bağlı:** başka bir projeden FetchContent ile kullanım. Önce bir deneme projesiyle doğrulanacak; çalışmazsa "Later" listesine taşınacak.
- **architecture.md:**
  - §5: doğrulanan viewType'lar, linter kısıtları.
  - §9: CI önbellek kararı, `FPGA_TEST_VERILATOR`.
  - §10: açık soru 1 kapanır; Verilator `VERILATOR_ROOT` bulgusu eklenir.
- **Temizlik:** kalan `.gitkeep` dosyaları silinir; codemap ve progress güncellenir.

## Sonra (Adım 3 dışında)
- `<n>_lint` hedefi: Verilator `--lint-only`, derleyici gerektirmez.
- Adım 4: Windows'ta uçtan uca doğrulama; kart gelince flash.
