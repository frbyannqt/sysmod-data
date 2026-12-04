@echo off
setlocal EnableExtensions DisableDelayedExpansion
color 0B
mode con cols=80 lines=38 >nul 2>&1

rem ------------------ BACKEND -------------
set "APP_TITLE=SCRCPY NEW UPDATE"
set "APP_VER=v2.2"
rem Teks pengumuman (diunduh launcher dari repo)
set "ANN_FILE=pengumuman.txt"
rem Nama file pengaturan milik pengguna
set "CFG_NAME=setting.txt"
rem Port adb wireless dan jumlah percobaan connect
set "WL_PORT=5555"
set "WL_TRIES=3"
rem Argumen scrcpy default (dipakai saat setting.txt belum ada)
set "DEF_ARGS=--keyboard=uhid --mouse=uhid --video-codec=h264 --max-size=0 --video-bit-rate=2M --max-fps=60 --video-buffer=30 --render-driver=direct3d --no-audio 
rem Argumen PAKSA: selalu ditaruh paling belakang, tidak bisa ditimpa setting.txt.
rem Mematikan shortcut Shift+klik (tengah=Home, kanan=Back) di mode uhid.
rem Butuh scrcpy 3.x. Kalau scrcpy lebih lama, kosongkan nilainya.
set "FORCE_ARGS=--mouse-bind=++++:++++"
rem Sumber paket modul (GitHub Releases) - dipakai kalau binary belum ada
set "GITHUB_USER=frbyannqt"
set "REPO_NAME=sysmod-data"
set "BRANCH=main"
set "PKG_X86=mod_x86.zip"
set "PKG_X64=mod_x64.zip"
rem ----------------------------------------------------------------------

rem Folder runtime = folder file ini berada (tanpa backslash akhir)
for %%I in ("%~dp0.") do set "RT=%%~fI"
if not defined SYS_HOME set "SYS_HOME=%RT%"

rem Cache permanen: kiriman Launcher (SYS_CACHE). Kalau dijalankan manual, default sendiri
if not defined LOCALAPPDATA set "LOCALAPPDATA=%USERPROFILE%\AppData\Local"
if not defined SYS_CACHE set "SYS_CACHE=%LOCALAPPDATA%\SysModCore"
set "CBIN=%SYS_CACHE%\bin"
set "VER_TMP=%SYS_CACHE%\bin_ver.new"
set "RAW_URL=https://raw.githubusercontent.com/%GITHUB_USER%/%REPO_NAME%/%BRANCH%"

rem Arsitektur: deteksi 32/64-bit
set "ARCH=32"
if /i "%PROCESSOR_ARCHITECTURE%"=="AMD64" set "ARCH=64"
if /i "%PROCESSOR_ARCHITECTURE%"=="IA64"  set "ARCH=64"
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" set "ARCH=64"
if defined PROCESSOR_ARCHITEW6432 set "ARCH=64"
title %APP_TITLE% %APP_VER%

rem Port server adb sendiri supaya tidak bentrok dengan adb milik pengguna,
rem dan kill-server di akhir tidak mematikan adb milik mereka.
set "ANDROID_ADB_SERVER_PORT=5038"
cd /d "%RT%"

rem --- CEK INTEGRITAS ---
set "_u1=frby"
set "_u2=annqt"
set "_ori=%_u1%%_u2%"
if not exist "%RT%\%ANN_FILE%" goto tamper_detected
findstr /i /c:"@%_ori%" "%RT%\%ANN_FILE%" >nul 2>&1
if errorlevel 1 goto tamper_detected

call :cfg_load

rem Siapkan adb + scrcpy (hasil: variabel BIN = folder yang berisi keduanya)
call :prep_bin
if errorlevel 1 goto boot_fail
set "ADB=%BIN%\adb.exe"
set "PATH=%BIN%;%PATH%"
goto menu

rem ====================================================================
rem  LAYAR ERROR
rem ====================================================================
rem Gagal menyiapkan modul (internet / jam / antivirus). Rincian sudah
rem ditampilkan oleh :prep_bin tepat di atas, jadi layar tidak dibersihkan.
:boot_fail
color 0C
echo(
echo    ----------------------------------------------------------------
echo    [!] GAGAL MENYIAPKAN MODUL ^(adb + scrcpy^)
echo(
echo    Cara memperbaiki:
echo      1. Pastikan internet aktif dan tanggal/jam laptop sudah benar
echo      2. Matikan VPN dan antivirus sementara, lalu jalankan ulang Launcher
echo      3. Kalau tetap gagal, screenshot layar ini dan kirim ke pembuat tool
echo(
echo    Tekan tombol apa saja untuk menutup...
pause >nul
exit /b 1

rem Integritas pengumuman gagal (berkas diubah / bukan versi resmi)
:tamper_detected
cls
color 0C
echo.
echo    [!] FATAL RUNTIME ERROR : 0x8004100E (CHECKSUM_MISMATCH)
echo    ----------------------------------------------------------------
echo    Gagal memuat komponen sistem. Berkas modul rusak, tidak lengkap,
echo    atau mengalami kegagalan verifikasi data stream.
echo.
echo    Silakan ambil berkas pembaruan / patch resmi untuk mengatasi eror ini.
echo.
echo    Tekan tombol apa saja untuk mengunduh update resmi...
pause >nul
start "" "https://www.tiktok.com/@frbyannqt"
exit /b 1

rem ====================================================================
rem  MENU UTAMA
rem ====================================================================
:menu
call :draw_header
echo    Pilih Menu:
echo    [1]  Koneksi Wireless
echo    [2]  Mulai Scrcpy
echo    [3]  Kunjungi TikTok Resmi
echo    [4]  Diagnosa ^(cek error^)
echo    [5]  Keluar
echo(
choice /c 12345 /n /m "   Pilih menu [1-5] : "
if errorlevel 5 goto menu_exit
if errorlevel 4 (call :do_diag & goto menu)
if errorlevel 3 (call :do_tiktok & goto menu)
if errorlevel 2 (call :do_play & goto menu)
if errorlevel 1 (call :do_wireless & goto menu)
goto menu

:menu_exit
rem Matikan server adb milik kita
adb kill-server >nul 2>&1
exit /b 0

rem ====================================================================
rem  MENU 1 : KONEKSI WIRELESS
rem  Alur: IP dibaca dari HP via USB, lalu tcpip, lalu adb connect.
rem ====================================================================
:do_wireless
call :draw_header
echo    [ KONEKSI WIRELESS ]
echo(
call :adb_up
if errorlevel 1 goto wl_adb

call :scan_dev
if defined DEV_USB goto wl_usb
if defined DEV_NET goto wl_already
if defined DEV_BAD goto wl_unauth
echo    [!] HP tidak terdeteksi.
echo        1. Colok HP ke laptop dengan kabel USB data ^(bukan kabel charger^)
echo        2. Aktifkan Opsi Pengembang ^> Debugging USB
echo        3. Izinkan pop-up "Allow USB debugging" di layar HP
call :show_adb
goto wl_end

:wl_usb
echo    HP terdeteksi via USB : %DEV_USB%

rem Ambil IP WiFi HP (interface wlan) sebelum mode tcpip diaktifkan
set "PHONE_IP="
for /f "tokens=2" %%A in ('adb -s "%DEV_USB%" shell ip -f inet addr show 2^>nul ^| findstr /c:"inet " ^| findstr /i "wlan"') do if not defined PHONE_IP for /f "delims=/" %%B in ("%%A") do set "PHONE_IP=%%B"
if not defined PHONE_IP goto wl_noip
echo    IP WiFi HP            : %PHONE_IP%

echo    Mengaktifkan mode wireless pada port %WL_PORT% ...
adb -s "%DEV_USB%" tcpip %WL_PORT% >nul 2>&1
if errorlevel 1 goto wl_notcp
ping -n 4 127.0.0.1 >nul

set "TRY=0"
:wl_connect
echo    Menghubungkan ke %PHONE_IP%:%WL_PORT% ...
adb connect %PHONE_IP%:%WL_PORT% 2>&1 | findstr /i /c:"connected to" >nul
if not errorlevel 1 goto wl_ok
set /a TRY+=1
if %TRY% GEQ %WL_TRIES% goto wl_fail
ping -n 3 127.0.0.1 >nul
goto wl_connect

:wl_ok
echo(
echo    [OK] Terhubung wireless ke %PHONE_IP%:%WL_PORT%
echo         Kabel USB sekarang boleh dicabut.
echo         Lanjut pilih menu [2] untuk mulai.
goto wl_end

:wl_already
echo    [OK] HP sudah terhubung via WiFi : %DEV_NET%
echo         Langsung pilih menu [2] untuk mulai.
goto wl_end

:wl_unauth
echo    [!] HP terdeteksi tetapi belum diizinkan atau status offline.
echo        Lihat layar HP, izinkan debugging USB, centang "Selalu izinkan",
echo        lalu coba lagi.
call :show_adb
goto wl_end

:wl_noip
echo    [!] IP WiFi HP tidak ditemukan.
echo        Pastikan HP tersambung ke WiFi yang sama dengan laptop
echo        ^(bukan data seluler^), lalu coba lagi.
goto wl_end

:wl_notcp
echo    [!] Gagal mengaktifkan mode wireless di HP. Cabut dan colok ulang kabel USB.
goto wl_end

:wl_fail
echo(
echo    [!] Gagal terhubung ke %PHONE_IP%:%WL_PORT%
echo        Pastikan HP dan laptop memakai jaringan WiFi yang sama,
echo        lalu coba lagi.
goto wl_end

:wl_adb
echo    [!] Server adb gagal dijalankan. Tutup aplikasi lain yang memakai adb,
echo        lalu coba lagi.
goto wl_end

:wl_end
call :wait_key
exit /b 0

rem ====================================================================
rem  MENU 2 : MULAI SCRCPY
rem ====================================================================
:do_play
call :draw_header
echo    [ MULAI SCRCPY ]
echo(
rem Baca ulang setting.txt supaya perubahan terbaru langsung dipakai
call :cfg_load
call :adb_up
if errorlevel 1 goto pl_adb

echo    Mencari HP ...
set "TRY=0"
:pl_scan
call :scan_dev
if not defined DEV_USB goto pl_chk_net
set "TARGET=%DEV_USB%"
set "MODE=Kabel USB"
goto pl_run
:pl_chk_net
if not defined DEV_NET goto pl_retry
set "TARGET=%DEV_NET%"
set "MODE=WiFi"
goto pl_run
:pl_retry
set /a TRY+=1
if %TRY% GEQ 3 goto pl_none
ping -n 3 127.0.0.1 >nul
goto pl_scan

:pl_none
if defined DEV_BAD goto pl_unauth
echo    [!] HP tidak terdeteksi.
echo        - Pakai kabel : colok USB data dan aktifkan Debugging USB
echo        - Pakai WiFi  : pilih menu [1] lebih dulu
call :show_adb
goto pl_end

:pl_unauth
echo    [!] HP terdeteksi tetapi belum diizinkan atau status offline.
echo        Lihat layar HP dan izinkan debugging USB, lalu coba lagi.
call :show_adb
goto pl_end

:pl_adb
echo    [!] Server adb gagal dijalankan. Tutup aplikasi lain yang memakai adb.
goto pl_end

:pl_run
echo    Target     : %TARGET%  [%MODE%]
echo    Pengaturan : %CFG_NAME%
echo(

rem Pastikan target app dipasang setelah TARGET HP terdeteksi
if /i "%S_SAMDEX_MODE%"=="on" call :detect_ff_package

echo    Scrcpy sedang berjalan. Tutup jendela scrcpy untuk kembali ke menu.
echo    Tekan tombol ALT untuk melepas kursor mouse.
echo(
if exist "%RT%\MsiFrame.exe" (
    "%RT%\MsiFrame.exe" "%RT%\scrcpy.exe" -s "%TARGET%" %USER_ARGS% %FORCE_ARGS%
) else if exist "%BIN%\MsiFrame.exe" (
    "%BIN%\MsiFrame.exe" "%BIN%\scrcpy.exe" -s "%TARGET%" %USER_ARGS% %FORCE_ARGS%
) else (
    scrcpy -s "%TARGET%" %USER_ARGS% %FORCE_ARGS%
)
set "RC=%errorlevel%"
if "%RC%"=="0" exit /b 0
echo(
echo    [!] Scrcpy berhenti dengan kode %RC%.
echo        Kemungkinan HP terputus atau argumen di %CFG_NAME% tidak valid.
echo        Hapus file %CFG_NAME% untuk kembali ke pengaturan awal.
goto pl_end

:pl_end
call :wait_key
exit /b 0

rem ====================================================================
rem  MENU 3 : KUNJUNGI TIKTOK RESMI
rem ====================================================================
:do_tiktok
call :draw_header
echo    [ TIKTOK RESMI PEMBUAT ]
echo(
echo    Sedang membuka profil TikTok resmi di browser...
start "" "https://www.tiktok.com/@frbyannqt"
call :wait_key
exit /b 0

rem ====================================================================
rem  MENU 4 : DIAGNOSA
rem ====================================================================
:do_diag
call :draw_header
echo    [ DIAGNOSA ]  ^(screenshot ini terus send ke wa gw di saluran kalo eror^)
echo(
echo    Arsitektur : %ARCH%-bit
echo    Tanggal/jam: %date% %time:~0,5%   ^(harus benar, kalau tidak unduhan bisa gagal^)
call :say_kv "Pengaturan :" "%CFG%"
call :say_kv "Argumen    :" "%USER_ARGS% %FORCE_ARGS%"
call :say_kv "Folder modul:" "%BIN%"
if defined SYS_OFFLINE echo    Mode       : offline ^(memakai salinan script tersimpan^)
echo(
echo    --- adb ---
adb version 2>&1 | findstr /i "version"
echo(
echo    --- scrcpy ---
scrcpy --version 2>&1 | findstr /b /i "scrcpy"
echo(
echo    --- perangkat ---
call :adb_up
call :show_adb
call :wait_key
exit /b 0

rem ====================================================================
rem  SUBRUTIN
rem ====================================================================

rem --- Cetak "label nilai" aman untuk path ber-karakter khusus (& dll) --
:say_kv
<nul set /p "=    %~1 %~2"
echo(
exit /b 0

rem --- Gambar header + area pengumuman ---------------------------------
:draw_header
cls
echo.
echo    %APP_TITLE%  -  %APP_VER%
echo    Arsitektur terdeteksi : %ARCH%-bit
if defined SYS_OFFLINE echo    [i] Mode offline: memakai salinan script tersimpan.
echo.
echo(
echo    [ PENGUMUMAN / UPDATE ]
if not exist "%RT%\%ANN_FILE%" goto hd_noann
for /f "usebackq delims=" %%A in ("%RT%\%ANN_FILE%") do echo      %%A
goto hd_end
:hd_noann
echo      Belum ada pengumuman.
:hd_end
echo.
echo(
exit /b 0

rem --- Tunggu tombol sebelum kembali ke menu ---------------------------
:wait_key
echo(
echo    Tekan tombol apa saja untuk kembali ke menu...
pause >nul
exit /b 0

rem ====================================================================
rem  SIAPKAN MODUL (adb + scrcpy)
rem  Hasil: BIN = folder berisi adb.exe + scrcpy.exe, errorlevel 0 = sukses
rem  Unduhan hanya terjadi 1x (pemakaian pertama) atau saat bin_ver.txt berubah
rem ====================================================================
:prep_bin
set "UPD=0"
set "VER_NEW="
rem 1) cache permanen
set "BIN=%CBIN%"
if exist "%BIN%\adb.exe" if exist "%BIN%\scrcpy.exe" goto pb_have
rem 2) binary berdampingan dengan script (dijalankan manual)
set "BIN=%RT%"
if exist "%BIN%\adb.exe" if exist "%BIN%\scrcpy.exe" exit /b 0
rem 3) folder mod_x86 / mod_x64 (susunan lama)
set "BIN=%RT%\mod_x86"
if "%ARCH%"=="64" set "BIN=%RT%\mod_x64"
if exist "%BIN%\adb.exe" if exist "%BIN%\scrcpy.exe" exit /b 0
goto pb_download

rem Cache sudah ada: cek bin_ver.txt (opsional, cepat, tidak fatal)
:pb_have
if defined SYS_OFFLINE exit /b 0
call :ver_check
if "%UPD%"=="1" goto pb_download
exit /b 0

:pb_download
set "PKG=%PKG_X86%"
if "%ARCH%"=="64" set "PKG=%PKG_X64%"
set "ZIPF=%SYS_CACHE%\%PKG%"
set "PART=%ZIPF%.part"
set "TMPD=%SYS_CACHE%\bin_tmp"
set "OLDD=%SYS_CACHE%\bin_old"
if exist "%SYS_CACHE%\" goto pb_dirok
md "%SYS_CACHE%" >nul 2>&1
if not exist "%SYS_CACHE%\" goto pb_nodir
attrib +h "%SYS_CACHE%" >nul 2>&1
:pb_dirok
rem Bersihkan sisa percobaan sebelumnya
call :pb_clean
if exist "%OLDD%\" rd /s /q "%OLDD%" >nul 2>&1
if not defined VER_NEW call :ver_get

echo(
echo    Sistem terdeteksi : %ARCH%-bit
if "%UPD%"=="1" echo    Ada pembaruan modul.
echo    [1/3] Mengunduh modul %ARCH%-bit ^(hanya sekali, belasan MB^)...
call :dl "https://github.com/%GITHUB_USER%/%REPO_NAME%/releases/latest/download/%PKG%" "%PART%"
if not "%DL_RC%"=="0" goto pb_dlfail
call :chk_file "%PART%"
if errorlevel 1 goto pb_bad
rem Unduhan selesai utuh: .part -> zip
move /y "%PART%" "%ZIPF%" >nul 2>&1
if errorlevel 1 goto pb_bad

echo    [2/3] Mengekstrak modul...
md "%TMPD%" >nul 2>&1
if not exist "%SystemRoot%\System32\tar.exe" goto pb_ps
"%SystemRoot%\System32\tar.exe" -xf "%ZIPF%" -C "%TMPD%" >nul 2>&1
if not errorlevel 1 goto pb_find
rem tar gagal: buang hasil parsial lalu coba PowerShell
rd /s /q "%TMPD%" >nul 2>&1
md "%TMPD%" >nul 2>&1
:pb_ps
set "DL_OUT=%ZIPF%"
set "DL_DIR=%TMPD%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Add-Type -AssemblyName System.IO.Compression.FileSystem;[IO.Compression.ZipFile]::ExtractToDirectory($env:DL_OUT,$env:DL_DIR)}catch{try{Expand-Archive -LiteralPath $env:DL_OUT -DestinationPath $env:DL_DIR -Force}catch{exit 1}}" >nul 2>&1
if errorlevel 1 goto pb_bad

:pb_find
rem Isi ZIP bisa langsung di root atau di dalam 1 subfolder
set "SRC="
if exist "%TMPD%\scrcpy.exe" set "SRC=%TMPD%"
if defined SRC goto pb_test
for /d %%D in ("%TMPD%\*") do if not defined SRC if exist "%%~fD\scrcpy.exe" set "SRC=%%~fD"
if not defined SRC goto pb_bad

rem Smoke test sebelum diaktifkan: file ada, > 0 byte, dan bisa dijalankan
:pb_test
call :chk_file "%SRC%\adb.exe"
if errorlevel 1 goto pb_bad
call :chk_file "%SRC%\scrcpy.exe"
if errorlevel 1 goto pb_bad
echo    [3/3] Menguji modul...
"%SRC%\scrcpy.exe" --version >nul 2>&1
if errorlevel 1 goto pb_bad
"%SRC%\adb.exe" version >nul 2>&1
if errorlevel 1 goto pb_bad

rem Aktifkan: bin lama dipindah ke bin_old, yang baru dipindah ke bin
if not exist "%CBIN%\" goto pb_swap
move /y "%CBIN%" "%OLDD%" >nul 2>&1
if exist "%CBIN%\" goto pb_locked
:pb_swap
move /y "%SRC%" "%CBIN%" >nul 2>&1
if exist "%CBIN%\scrcpy.exe" goto pb_ok
rem Gagal memindahkan: kembalikan bin lama
if exist "%CBIN%\" rd /s /q "%CBIN%" >nul 2>&1
if exist "%OLDD%\" move /y "%OLDD%" "%CBIN%" >nul 2>&1
goto pb_bad

:pb_ok
if exist "%OLDD%\" rd /s /q "%OLDD%" >nul 2>&1
call :pb_clean
rem Simpan versi biner (kalau bin_ver.txt tersedia di repo)
if exist "%VER_TMP%" move /y "%VER_TMP%" "%SYS_CACHE%\bin_ver.txt" >nul 2>&1
set "BIN=%CBIN%"
exit /b 0

rem Bersihkan file sementara (TIDAK menyentuh bin yang valid maupun bin_ver.new)
:pb_clean
if exist "%PART%" del /f /q "%PART%" >nul 2>&1
if exist "%ZIPF%" del /f /q "%ZIPF%" >nul 2>&1
if exist "%TMPD%\" rd /s /q "%TMPD%" >nul 2>&1
exit /b 0

rem Semua jalur gagal berakhir di sini.
rem Kalau ini hanya pembaruan dan bin lama masih valid, tetap pakai bin lama.
:pb_end_fail
call :pb_clean
if exist "%VER_TMP%" del /f /q "%VER_TMP%" >nul 2>&1
if not "%UPD%"=="1" exit /b 1
echo(
echo    [i] Pembaruan modul gagal, memakai versi yang sudah tersimpan.
ping -n 3 127.0.0.1 >nul
set "BIN=%CBIN%"
exit /b 0

:pb_nodir
echo(
echo    [!] Gagal membuat folder cache modul.
echo        Pastikan akun Windows boleh menulis ke folder AppData.
exit /b 1

:pb_dlfail
echo(
if "%DL_RC%"=="6"  goto pb_net
if "%DL_RC%"=="7"  goto pb_net
if "%DL_RC%"=="28" goto pb_slow
if "%DL_RC%"=="22" goto pb_404
if "%DL_RC%"=="35" goto pb_ssl
if "%DL_RC%"=="51" goto pb_ssl
if "%DL_RC%"=="58" goto pb_ssl
if "%DL_RC%"=="60" goto pb_ssl
if "%DL_RC%"=="77" goto pb_ssl
echo    [!] Gagal mengunduh modul ^(kode %DL_RC%^).
echo        Periksa internet, matikan VPN/antivirus sementara, lalu coba lagi.
goto pb_end_fail
:pb_net
echo    [!] Tidak ada koneksi internet atau GitHub tidak bisa dijangkau.
echo        Pastikan WiFi/internet aktif, lalu jalankan ulang.
goto pb_end_fail
:pb_slow
echo    [!] Koneksi terlalu lambat sehingga unduhan terputus. Coba lagi.
goto pb_end_fail
:pb_404
echo    [!] File modul tidak ditemukan di server. Hubungi pembuat tool.
goto pb_end_fail
:pb_ssl
echo    [!] Koneksi aman gagal. Penyebab tersering: JAM LAPTOP SALAH.
echo        Cek tanggal dan jam laptop ^(aktifkan Set time automatically^),
echo        lalu jalankan ulang.
goto pb_end_fail

:pb_locked
echo(
echo    [!] Modul lama sedang dipakai program lain ^(adb/scrcpy masih berjalan^).
echo        Tutup semua jendela scrcpy/adb, lalu jalankan ulang.
goto pb_end_fail

:pb_bad
echo(
echo    [!] Modul rusak, tidak lengkap, atau diblokir antivirus.
echo        Matikan antivirus sementara lalu jalankan ulang. File rusak sudah dibersihkan.
goto pb_end_fail

rem --- Unduh dengan progress bar: %1=URL  %2=file tujuan -> DL_RC (0=sukses) ---
:dl
set "DL_URL=%~1"
set "DL_OUT=%~2"
set "DL_RC=0"
where curl.exe >nul 2>&1
if errorlevel 1 goto dl_ps
rem stderr SENGAJA tidak disembunyikan supaya progress bar tampil
curl.exe -L -f -# --connect-timeout 15 --max-time 180 --retry 2 -o "%DL_OUT%" "%DL_URL%"
set "DL_RC=%errorlevel%"
goto dl_chk
:dl_ps
echo        ^(Windows lama: unduhan tanpa progress bar, mohon tunggu...^)
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{[Net.ServicePointManager]::SecurityProtocol=3072;$r=[Net.WebRequest]::Create($env:DL_URL);$r.Timeout=15000;$r.ReadWriteTimeout=30000;$s=$r.GetResponse().GetResponseStream();$f=[IO.File]::Create($env:DL_OUT);$b=New-Object byte[] 65536;while(($n=$s.Read($b,0,65536)) -gt 0){$f.Write($b,0,$n)};$f.Close();$s.Close()}catch{exit 1}" >nul 2>&1
set "DL_RC=%errorlevel%"
:dl_chk
if not "%DL_RC%"=="0" exit /b 0
if not exist "%DL_OUT%" set "DL_RC=99"
exit /b 0

rem --- Cek file ada dan ukurannya > 0 : %1=file -> errorlevel 0/1 ---
:chk_file
set "_sz=0"
if not exist "%~1" exit /b 1
for %%F in ("%~1") do set "_sz=%%~zF"
if "%_sz%"=="0" exit /b 1
exit /b 0

rem --- bin_ver.txt (OPSIONAL): baca versi remote ke VER_NEW + file VER_TMP ---
rem Kalau 404 / offline / kosong: VER_NEW kosong, tidak ada yang gagal.
:ver_get
set "VER_NEW="
if defined SYS_OFFLINE exit /b 0
where curl.exe >nul 2>&1
if errorlevel 1 exit /b 0
if exist "%VER_TMP%" del /f /q "%VER_TMP%" >nul 2>&1
curl.exe -fsSL --connect-timeout 2 --max-time 3 -o "%VER_TMP%" "%RAW_URL%/bin_ver.txt" >nul 2>&1
if errorlevel 1 goto vg_none
for /f "usebackq delims=" %%V in ("%VER_TMP%") do if not defined VER_NEW set "VER_NEW=%%V"
if defined VER_NEW exit /b 0
:vg_none
if exist "%VER_TMP%" del /f /q "%VER_TMP%" >nul 2>&1
exit /b 0

rem --- Bandingkan versi remote dengan versi lokal -> UPD=1 jika berbeda ---
:ver_check
set "UPD=0"
call :ver_get
if not defined VER_NEW exit /b 0
set "VER_OLD="
if exist "%SYS_CACHE%\bin_ver.txt" for /f "usebackq delims=" %%V in ("%SYS_CACHE%\bin_ver.txt") do if not defined VER_OLD set "VER_OLD=%%V"
if "%VER_NEW%"=="%VER_OLD%" goto vc_same
set "UPD=1"
exit /b 0
:vc_same
if exist "%VER_TMP%" del /f /q "%VER_TMP%" >nul 2>&1
exit /b 0

rem --- Nyalakan server adb (dengan pesan supaya tidak terlihat macet) --
:adb_up
echo    Menyalakan adb, mohon tunggu...
adb start-server >nul 2>&1
exit /b %errorlevel%

rem --- Tampilkan daftar perangkat mentah dari adb ----------------------
:show_adb
echo(
echo    Daftar perangkat menurut adb:
adb devices -l 2>&1
exit /b 0

rem --- Pindai perangkat adb --------------------------------------------
rem  Hasil: DEV_USB = ID kabel USB, DEV_NET = ID IP:port WiFi,
rem         DEV_BAD = perangkat unauthorized atau offline
:scan_dev
set "DEV_USB="
set "DEV_NET="
set "DEV_BAD="
for /f "tokens=1,2" %%A in ('adb devices 2^>nul') do call :classify "%%A" "%%B"
exit /b 0

:classify
set "_id=%~1"
set "_st=%~2"
if "%_id:~0,1%"=="*" exit /b 0
if /i "%_id%"=="List" exit /b 0
if /i "%_id:~0,9%"=="emulator-" exit /b 0
if /i not "%_st%"=="device" goto cls_bad
rem ID yang mengandung titik dua adalah koneksi jaringan (IP:port)
set "_chk=%_id::=%"
if not "%_chk%"=="%_id%" goto cls_net
if not defined DEV_USB set "DEV_USB=%_id%"
exit /b 0
:cls_net
if not defined DEV_NET set "DEV_NET=%_id%"
exit /b 0
:cls_bad
set "DEV_BAD=%_id%"
exit /b 0

rem --- Muat pengaturan dari setting.txt (Hybrid Auto-Detect Format Lama) ---
:cfg_load
set "CFG=%SYS_HOME%\%CFG_NAME%"
if exist "%CFG%" goto cfg_check_format
call :cfg_make "%CFG%"
if exist "%CFG%" goto cfg_read

set "CFG=%APPDATA%\%CFG_NAME%"
if exist "%CFG%" goto cfg_check_format
call :cfg_make "%CFG%"
goto cfg_read

:cfg_check_format
rem Cek format lama CLI secara akurat (mencari argumen bawaan, bukan sekadar tanda strip)
findstr /i /c:"--keyboard" "%CFG%" >nul 2>&1
if not errorlevel 1 goto cfg_do_migrate
findstr /i /c:"--video-codec" "%CFG%" >nul 2>&1
if not errorlevel 1 goto cfg_do_migrate
goto cfg_read

:cfg_do_migrate
echo    [*] Format setting.txt versi lama terdeteksi.
echo        Memperbarui ke format baru [MODE SAMDEX]...
copy /y "%CFG%" "%CFG%.bak" >nul 2>&1
call :cfg_make "%CFG%"

:cfg_read
rem Nilai default jika file kosong / opsi belum diisi
set "S_SIZE=0"
set "S_BITRATE=2M"
set "S_FPS=60"
set "S_BUF=30"
set "S_SAMDEX_MODE=on"
set "S_SAMDEX_RES=2100x600"
set "S_SAMDEX_DPI=240"
set "S_FF_VER=biasa"
set "S_DRIVER=direct3d"
set "S_AUDIO=Tidak"

rem Baca baris Key = Value
for /f "usebackq tokens=1,* delims==" %%A in ("%CFG%") do (
    set "_k=%%A"
    set "_v=%%B"
    if defined _k if defined _v (
        for /f "tokens=* delims= " %%X in ("%%A") do set "_k=%%X"
        for /f "tokens=* delims= " %%Y in ("%%B") do set "_v=%%Y"
        call :cfg_parse
    )
)

rem Rakit perintah scrcpy dasar
set "USER_ARGS=--keyboard=uhid --mouse=uhid --video-codec=h264"

if not "%S_SIZE%"=="0" (
    set "USER_ARGS=%USER_ARGS% --max-size=%S_SIZE%"
)

set "USER_ARGS=%USER_ARGS% --video-bit-rate=%S_BITRATE% --max-fps=%S_FPS% --video-buffer=%S_BUF% --render-driver=%S_DRIVER%"

if /i "%S_AUDIO%"=="Tidak" (
    set "USER_ARGS=%USER_ARGS% --no-audio"
)

rem Mode Samdex (Virtual Display + Auto Launch Free Fire)
if /i "%S_SAMDEX_MODE%"=="on" (
    set "USER_ARGS=%USER_ARGS% --new-display=%S_SAMDEX_RES%/%S_SAMDEX_DPI%"
    call :detect_ff_package
)
exit /b 0

:cfg_parse
if /i "%_k%"=="RESOLUSI" (
    echo %_v% | findstr /i "x" >nul 2>&1
    if errorlevel 1 (
        set "S_SIZE=%_v%"
    ) else (
        set "S_SAMDEX_RES=%_v%"
    )
)
if /i "%_k%"=="BITRATE"       set "S_BITRATE=%_v%"
if /i "%_k%"=="MAX FPS"       set "S_FPS=%_v%"
if /i "%_k%"=="BUFFER"        set "S_BUF=%_v%"
if /i "%_k%"=="MODE"          set "S_SAMDEX_MODE=%_v%"
if /i "%_k%"=="DPI"           set "S_SAMDEX_DPI=%_v%"
if /i "%_k%"=="FREE FIRE" (
    rem Bersihkan spasi depan/belakang pada value
    for /f "tokens=* delims= " %%Z in ("%_v%") do set "S_FF_VER=%%Z"
)
if /i "%_k%"=="Driver"        set "S_DRIVER=%_v%"
if /i "%_k%"=="audio"         set "S_AUDIO=%_v%"
exit /b 0

rem --- Deteksi dan Set Paket Free Fire (Biasa vs MAX) ---
:detect_ff_package
set "PKG_FF=com.dts.freefireth"
set "PKG_MAX=com.dts.freefiremax"
set "TARGET_PKG="

rem 1. Tentukan target default sesuai pilihan di setting.txt
echo %S_FF_VER% | findstr /i "max" >nul 2>&1
if not errorlevel 1 (
    set "TARGET_PKG=%PKG_MAX%"
) else (
    set "TARGET_PKG=%PKG_FF%"
)

rem 2. Jalankan verifikasi ADB HANYA jika perangkat HP sudah terdeteksi
if not defined TARGET goto set_pkg_arg

rem Cek apakah paket pilihan terpasang di HP
adb -s "%TARGET%" shell pm path %TARGET_PKG% >nul 2>&1
if errorlevel 1 (
    rem Kalau pilihan user tidak ditemukan di HP, baru fallback ke versi satunya
    if "%TARGET_PKG%"=="%PKG_MAX%" (
        adb -s "%TARGET%" shell pm path %PKG_FF% >nul 2>&1
        if not errorlevel 1 set "TARGET_PKG=%PKG_FF%"
    ) else (
        adb -s "%TARGET%" shell pm path %PKG_MAX% >nul 2>&1
        if not errorlevel 1 set "TARGET_PKG=%PKG_MAX%"
    )
)

:set_pkg_arg
if defined TARGET_PKG (
    set "FORCE_ARGS=%FORCE_ARGS% --start-app=%TARGET_PKG%"
)
exit /b 0

rem --- Template setting.txt otomatis ---
:cfg_make
(
  echo [TAMPILAN]
  echo RESOLUSI = 0
  echo BITRATE = 2M
  echo MAX FPS = 60
  echo BUFFER = 30
  echo.
  echo [MODE SAMDEX]
  echo MODE = on
  echo RESOLUSI = 2100x600
  echo DPI = 240
  echo # Pilihan: biasa / max
  echo FREE FIRE = biasa
  echo.
  echo [SISTEM]
  echo # Driver grafis: direct3d ^(Bawaan aman^), opengl, software
  echo Driver = direct3d
  echo.
  echo # Masukin suara HP ke laptop: Ya / Tidak
  echo audio = Tidak
) 2>nul >%1
exit /b 0
