# Adım 2 Planı — Toolchain sağlama + CMake API

## Bağlam
Adım 1'de iskelet, `.gitignore` ve `CLAUDE.md` hazırlandı. Adım 2, sistemin kalbini kuruyor:
1. Araçları tespit eden ve eksikse taşınabilir binary'leri `.toolchain/` dizinine indiren katman.
2. Kullanıcının `CMakeLists.txt` içinde çağıracağı fonksiyonlar: `add_verilog_library`,
   `add_verilog_simulation`, `add_fpga_bitstream`.

Hedef makine boş bir Windows 11 (CMake 4.3.2 var; Python, Ninja, make ve derleyici yok). Bu
yüzden her şey **CMake script modu** (`cmake -P`) ile yazılacak. Asgari CMake sürümü 3.25: hem
`cmake -E env --modify` için hem de preset v6 için gerekli.

Sürüm bilgileri:
- OSS CAD Suite `2026-11-22` ve openXC7 `2026-11-27` (birlikte doğrulanmış çift)
- Ninja `v1.13.2` (assetler: `ninja-win.zip`, `ninja-mac.zip`, `ninja-linux.zip`, `ninja-linux-aarch64.zip`)

Adresler ve openXC7 SHA256 değerleri hafızada (`reference-toolchain-sources.md`).

## Yeni bulgu (plan sırasında)
openXC7'nin demo Makefile'ı eski bir CLI kullanıyor (`--chipdb --xdc --fasm`) ve bitstream'i
`fpga-as` ile üretiyor. Dağıtım paketinin envanteri ise himbaechel stilini (`--device <part>
-o xdc= -o fasm=`) ve `fasm2frames` + `xc7frames2bit` araçlarını gösteriyor. Hangisinin geçerli
olduğunu tahmin etmeyeceğim, **çalışma anında kontrol edeceğim**:
- configure sırasında `nextpnr-xilinx --help` çıktısı okunur → `FPGA_NEXTPNR_CLI_STYLE` = `HIMBAECHEL` veya `LEGACY`
- `fpga-as` varsa onu, yoksa `fasm2frames` + `xc7frames2bit` kullanılır

## Alt adımlar (her biri ayrı doğrulanır)

### 2a — Sürüm sabitleme, indirme ve bootstrap
**`cmake/FPGAToolchainVersions.cmake`** — tüm sürümlerin tek kaynağı:
- Her paket için etiket, URL şablonu ve platform başına SHA256 tablosu.
- `fpga_host_platform(<out>)` fonksiyonu: `cmake_host_system_information(OS_NAME OS_PLATFORM)`
  ile şu anahtarlardan birini döndürür: `windows-x64`, `linux-x64`, `linux-arm64`,
  `darwin-arm64`, `darwin-x64`.
  - Rosetta altında çalışan x64 CMake'te `sysctl hw.optional.arm64` kontrol edilir ve arm64 seçilir.
- openXC7 platform eşlemesi ayrı tutulur (`windows-amd64`, `linux-x86-64`, `darwin-arm64`).
  Diğer platformlar "desteklenmiyor" sayılır.

**`cmake/FPGAToolchainProvision.cmake`** — script modunda da çalışan yardımcılar:
- `fpga_provision_bundle(<bundle> [FORCE])`:
  1. Paketin damga dosyası (`.fpga-bundle-stamp`) etiket ve SHA256 ile eşleşiyorsa hiçbir şey yapmaz.
  2. `file(LOCK .toolchain/.lock)` alır. Böylece VS Code ve terminal aynı anda configure etse de iki indirme çakışmaz.
  3. `file(DOWNLOAD ... EXPECTED_HASH SHA256=… TLS_VERIFY ON INACTIVITY_TIMEOUT)` ile `downloads/<asset>.part` dosyasına indirir, 3 kez dener, sonra adını değiştirir.
     - Hash'i doğru bir arşiv önceden inmişse yeniden indirmez. CMake kaldığı yerden devam etmeyi desteklemediği için `CLAUDE.md`'deki "resumable" ifadesi düzeltilecek.
  4. `file(ARCHIVE_EXTRACT)` ile `.tmp-<bundle>/` dizinine açar. Tek bir üst klasör varsa onu düzleştirir, sonra `file(RENAME)` ile atomik olarak yerine taşır. Ninja için `file(CHMOD)` çalıştırır.
  5. Damgayı ve `.toolchain/toolchain-manifest.cmake` dosyasını yazar.
- Laboratuvarlar için iki seçenek:
  - `FPGA_TOOLCHAIN_ARCHIVE_DIR`: önceden indirilmiş arşivler (örneğin USB bellekten).
  - `FPGA_DOWNLOAD_MIRROR`: yerel ayna.
- Proxy için libcurl'ün `https_proxy` ortam değişkeni zaten kullanılıyor.

**`cmake/scripts/bootstrap.cmake`** — tek kurulum yolu:
- `cmake [-DFPGA_BUNDLES=ninja;oss-cad-suite;openxc7] -P cmake/scripts/bootstrap.cmake`
- Varsayılan: platform destekliyorsa üç paket birden.
- Sonunda bir özet yazdırır ve `doctor` betiğini çalıştırır.

**Sarmalayıcılar:** `scripts/bootstrap.ps1` (PowerShell 5.1 uyumlu, `&&` yok) ve `scripts/bootstrap.sh`.
- Yalnızca CMake'in varlığını ve sürümünün ≥ 3.25 olduğunu kontrol ederler.
- CMake yoksa kurulum ipucu verirler: `winget install Kitware.CMake` / `brew` / `apt` / `pip install cmake`.
- Sonra `cmake -P` çağırırlar.

**SHA256 sabitleme:**
- Windows paketlerini (yaklaşık 760 MB) gerçekten indirip açacağım; zaten bu makinede test için gerekiyorlar.
- Diğer OSS CAD Suite platformlarının ve Ninja zip'lerinin hash'lerini, diske yazmadan
  `curl | sha256sum` ile akış halinde hesaplayıp sabitleyeceğim. Bu yaklaşık 2,5 GB ek trafik demek.
- openXC7 hash'leri resmî `SHA256SUMS` dosyasından alınacak.

**İndirme sonrası paket incelemesi** (`CLAUDE.md` §12'deki açık soruları kapatır):
- `environment.bat` / `environment.ps1` içeriği: `PATH`'e `bin` ve `lib`, `PYTHON_EXECUTABLE`,
  `SSL_CERT_FILE`, `OPENFPGALOADER_SOJ_DIR`, Qt/GTK değişkenleri. Bunlar `FPGA_TOOLCHAIN_ENV`
  listesine aktarılacak.
- Python'un yeri, `fasm2frames` exe mi yoksa `.py` mi, `fpga-as` var mı, paket Ninja ve Graphviz `dot` içeriyor mu.
- `nextpnr-xilinx --help` çıktısı.

### 2b — Araç tespiti, doctor ve presetler
**`cmake/toolchain-fpga.cmake`**
- `include_guard(GLOBAL)`. Hem `CMAKE_TOOLCHAIN_FILE` olarak hem de `include()` ile çalışır.
- `FPGA_TOOLCHAIN_DIR`: önce cache değişkeni, sonra ortam değişkeni, sonra varsayılan `<repo>/.toolchain`.
- Seçenekler:
  - `FPGA_TOOLCHAIN_MODE` = `AUTO` | `SYSTEM` | `MANAGED`
  - `FPGA_AUTO_DOWNLOAD` = `ON`
- `fpga_find_tool(<VAR> NAMES … BUNDLE … [OPTIONAL])`. Arama sırası: açıkça verilen değişken → `.toolchain` → PATH → otomatik indirme.
- Araç listesi:
  - **oss-cad-suite:** `YOSYS`, `IVERILOG`, `VVP`, `VERILATOR`, `OPENFPGALOADER`, `SURFER`, `GTKWAVE`, `PYTHON3`
  - **openxc7:** `NEXTPNR_XILINX`, `FASM2FRAMES`, `XC7FRAMES2BIT`, `FPGA_AS` (isteğe bağlı)
  - **isteğe bağlı sistem araçları:** `DOT`, `NETLISTSVG`, `VSCODE` (Windows'ta `code.cmd`)
- Generator Ninja ise ve `CMAKE_MAKE_PROGRAM` boşsa, yönetilen `ninja${CMAKE_HOST_EXECUTABLE_SUFFIX}` atanır.
  Ninja yoksa toolchain dosyası onu kendisi indirir. Böylece bootstrap çalıştırılmadan doğrudan
  `cmake --preset default` da çalışmalı. CMake'in bu sırayı gerçekten izlediğini 2b'de test edeceğim.
- OSS CAD Suite configure sırasında, araç eksikse indirilir. Öncesinde "≈600 MB indiriliyor" diye açık bir mesaj basılır.
- openXC7 **burada indirilmez**. `fpga_require_bundle(openxc7)` fonksiyonu sunulur; ilk `add_fpga_bitstream()` çağrısı onu tetikler.
- `FPGA_BITSTREAM_SUPPORTED` değişkeni ayarlanır.
- Sistem Yosys'i yönetilen openXC7 ile birlikte kullanılıyorsa uyarı verilir.

**`cmake/scripts/doctor.cmake`:** platformu, modu, her aracın yolunu ve sürümünü (`-V`/`--version`) ve desteklenen akışları tablo olarak yazdırır.

**`CMakePresets.json` (v6):**
- `default`: Ninja, `build/`, `toolchainFile`.
- `ci`: `FPGA_TOOLCHAIN_MODE=MANAGED`.
- Her ikisi için build/test presetleri.
- `workflowPresets`: `cmake --workflow --preset default` tek komutla configure + build + test yapar.

**Kök `CMakeLists.txt`:**
- `project(... LANGUAGES NONE)`
- Kaynak dizini içinde build yapılmasını engeller.
- `include(FPGATargets)`
- `examples/` ve `tests/` varsa `add_subdirectory` ile ekler.

### 2c — Simülasyon API'si
**`cmake/FPGATargets.cmake` (1. kısım)**
- Dahili yardımcılar:
  - `_fpga_tool_command(<out> <exe> args…)`: komutun başına `cmake -E env --modify PATH=path_list_prepend:<dir>…` ve ek ortam değişkenlerini ekler.
  - `_fpga_collect(...)`: LINK zincirini özyinelemeli düzleştirir, ziyaret kümesi tutar, tekrarları atar, sırayı korur.
  - `_fpga_add_to_aggregate(<agg> <target>)`: ortak hedefe ekler. `FPGA_AGGREGATE_TARGETS=ON` ile kapatılabilir, ad çakışmasına karşı koruma var.
- `enable_testing()` modül yüklenirken çağrılır.
- **`add_verilog_library`:**
  - `add_library(<n> INTERFACE)` oluşturur.
  - `FPGA_SOURCES`, `FPGA_INCLUDE_DIRS`, `FPGA_DEFINES`, `FPGA_LINK` özelliklerini mutlak yollarla saklar.
- **`add_verilog_simulation`:**
  1. `templates/fpga_sim_wrapper.sv.in` şablonundan `<bin>/<n>/fpga_sim_wrapper.sv` üretilir (testbench örneği + `$dumpfile`/`$dumpvars`).
  2. **Icarus derleme:** `iverilog -g2012 -Wall -s fpga_sim_wrapper …` → `.vvp`. Kaynaklara bağlı bir custom command olduğu için yalnızca gerektiğinde yeniden derlenir.
  3. **Çalıştırma:** `<n>_sim` her seferinde yeniden çalışır (Vivado'daki "Run Simulation" gibi). Komut `cmake -P scripts/run_sim.cmake` üzerinden çalışır:
     - simülatör çıktısı canlı akar (`USES_TERMINAL`);
     - çıkış kodu ve `TEST PASSED` / `FATAL|ERROR|FAILED` kalıpları birlikte değerlendirilir;
     - böylece `$fatal`'ın sürüme göre farklı çıkış kodu vermesi sorunu ortadan kalkar;
     - başarısız olsa bile dalga formu hata ayıklama için korunur.
  4. **Verilator:** `--binary --timing --trace-fst`. C++ derleyicisi ve make yoksa açıklayıcı bir `FATAL_ERROR` verir. Bu makinede test edilemeyecek; Linux CI'da Adım 3'te test edilecek.
  5. **`<n>_wave`:** `scripts/open_wave.cmake` dalga formunu açar. `FPGA_WAVE_VIEWER` = `VSCODE` (`code -r`) | `SURFER` | `GTKWAVE` | `NONE`. Varsayılan: `code` bulunursa VSCODE, yoksa paketteki Surfer.
  6. **CTest:** `sim.<n>` testi = `cmake --build <bin> --target <n>_sim`, etiketi `sim`.
  7. **Ortak hedefler:** `sim` hepsini çalıştırır; `wave` ilk tanımlanan ya da `FPGA_DEFAULT_WAVE_TARGET` ile seçilen simülasyonu açar.

### 2d — Sentez → bitstream → rapor → yükleme
**`cmake/boards/basys3.cmake`:**
- `FPGA_BOARD_PART=xc7a35tcpg236-1`, `FAMILY=artix7`, `OPENFPGALOADER_BOARD=basys3`, `CLOCK_MHZ=100`.

**`add_fpga_bitstream` (FPGATargets 2. kısım):**
- Kart dosyasını yükler, `fpga_require_bundle(openxc7)` çağırır.
- Platform desteklenmiyorsa hedefler yine oluşturulur ama açıklayıcı bir mesaj basıp hata verir.
- Yosys komutları, Windows'ta tırnak sorunu yaşamamak için **script dosyası** olarak üretilir: `templates/synth.ys.in`, `templates/schematic.ys.in`.
- **`<n>_synth`:** `read_verilog -sv`, `synth_xilinx -flatten -abc9 -arch xc7 -top`, `tee -o <n>_utilization_synth.txt stat -tech xilinx`, `write_json`. Log: `yosys -l`.
- **`<n>_schematic`:** `hierarchy; proc; opt; clean; show -format dot -prefix …` ile `.dot` üretilir. `DOT` bulunursa `.svg`, `NETLISTSVG` bulunursa ek bir SVG de üretilir.
- **`<n>_pnr`:**
  - Birden fazla XDC varsa `cmake -E cat` ile tek dosyada birleştirilir.
  - `nextpnr-xilinx` CLI stiline göre çağrılır: `--device`, `-o xdc=` / `-o fasm=` (veya `LEGACY` stili), `--report <n>_report.json`, `--log`, `--freq <FREQ_MHZ|board clock>`.
- **`<n>_bitstream`:**
  - `fpga-as` varsa onunla; yoksa `fasm2frames --part … --db-root <db>/artix7` ve ardından `xc7frames2bit --part_file …/part.yaml` ile.
  - Sonra `scripts/check_bitstream.cmake` dosyanın boş olmadığını ve Xilinx senkron kelimesini (`AA995566`, `file(READ HEX)` ile) kontrol eder; tutmazsa build başarısız olur.
- **`<n>_report`:** `scripts/report.cmake`, `report.json` dosyasını `string(JSON)` ile okur.
  - Ham bel tipleri anlaşılır adlara çevrilir: LUT, FF, CARRY4, BRAM, DSP, IO, BUFG.
  - Kullanılan / mevcut / % tablosu ve saat başına Fmax ile hedef değeri gösterilir.
  - Yosys `stat` özeti eklenir.
  - Hem terminale basılır hem `<n>_report.md` dosyasına yazılır.
- **`<n>_flash`:** `openFPGALoader -b basys3 <bit>` (SRAM). **`<n>_flash_persist`:** `-f` ile SPI flash'a yazar. Gerekirse `OPENFPGALOADER_SOJ_DIR` ortam değişkeni ayarlanır.
- **Ortak hedefler:** `synth`, `schematic`, `pnr`, `bitstream`, `report`, `flash` (`FPGA_DEFAULT_FLASH_TARGET`).
- **CTest:** `synth.<n>` (etiket `synth`) ve `bitstream.<n>` (etiket `bitstream`, zaman aşımı 900 s).

### 2e — Framework duman testi ve belge güncellemesi
- **`tests/smoke/`:** Adım 2'yi uçtan uca doğrulamak için gereken en küçük tasarım.
  - `blinky.sv` (sayaç → LED)
  - `tb_blinky.sv` (kendi sonucunu kontrol eder)
  - `blinky_basys3.xdc` (clk W5, led[0] U16)
  - `CMakeLists.txt` (iki API çağrısı)
  - Asıl örnek proje `examples/basys3_counter` Adım 3'te gelecek.
- **`tests/CMakeLists.txt`:**
  - Smoke projesini ekler.
  - Bilerek başarısız olan bir testbench ile `sim.smoke_fail` testi eklenir (`WILL_FAIL TRUE`). Böylece hata tespitinin kendisi de sürekli test edilir.
- **Belgeler:** `.gitkeep` dosyaları silinir. `CLAUDE.md` güncellenir: §4 gerçek komutlar, §12 kapanan sorular, "resumable" düzeltmesi, §11'de Adım 2 işaretlenir. Hafızada `project-progress-handoff.md` ve `reference-toolchain-sources.md` (yeni SHA256'lar) güncellenir.

## Oluşturulacak dosyalar
`cmake/`:
- `FPGAToolchainVersions.cmake`, `FPGAToolchainProvision.cmake`, `toolchain-fpga.cmake`, `FPGATargets.cmake`
- `boards/basys3.cmake`
- `templates/{fpga_sim_wrapper.sv.in, synth.ys.in, schematic.ys.in}`
- `scripts/{bootstrap, doctor, run_sim, open_wave, report, check_bitstream}.cmake`

Diğerleri:
- `scripts/{bootstrap.ps1, bootstrap.sh}`
- `CMakePresets.json`, `CMakeLists.txt`
- `tests/CMakeLists.txt`, `tests/smoke/*`

## Doğrulama (bu makinede, Windows 11)
1. `powershell -File scripts/bootstrap.ps1` ile yaklaşık 760 MB indirme ve açma. İkinci çalıştırmada hiçbir şey yapmamalı (damga kontrolü). Git Bash'ten `scripts/bootstrap.sh` de denenecek.
2. `cmake -P cmake/scripts/doctor.cmake`: tüm araçlar bulunmalı.
3. `.toolchain/ninja` silinip temiz bir `cmake --preset default` çalıştırılacak. Toolchain dosyası Ninja'yı kendisi indirmeli.
4. `cmake --build --preset default --target sim`: `TEST PASSED` görülmeli ve `.fst` dosyası oluşmalı. `smoke_fail` testi başarısız sonuç vermeli.
5. `--target bitstream`: `.bit` oluşmalı ve senkron kelime kontrolünden geçmeli. `--target report` kullanım tablosunu, `--target schematic` `.dot` dosyasını üretmeli.
6. `ctest --preset default` tamamen geçmeli. `cmake --workflow --preset default` da çalışmalı.
7. Hata yolları:
   - `-DFPGA_TOOLCHAIN_MODE=SYSTEM` ile araç yokken anlaşılır bir hata alınmalı.
   - Yanlış SHA256 verildiğinde indirme reddedilmeli.
8. **Çalıştırılmayacaklar** (açıkça raporlanacak):
   - `flash`: kart bağlı olup olmadığını sormadan çalıştırmayacağım.
   - Verilator: bu makinede derleyici yok.
   - macOS ve Linux: Adım 3'teki CI ile test edilecek.
