# Графический установщик Zarya OS на базе Anaconda WebUI (прототипы a1–c9)

Это **отдельный installer-образ**, не целевой образ Zarya OS. Он собирается из `quay.io/fedora/fedora-bootc:45`, в который добавляются Anaconda, Cockpit/Anaconda WebUI, `gnome-kiosk` и Firefox. Целевой payload (`10.10.0.1:5000/zarya-os:0.1-dev`) встраивается в ISO при сборке и устанавливается из `containers-storage:`.

Решение о выборе инструмента — D-031; требования к UX и установке рядом с существующей ОС — D-030. Подробный ход проверок, найденные ограничения загрузчика и снимки экрана — в [docs/installer-anaconda.md](../../docs/installer-anaconda.md).

## Файлы

- `Containerfile` — installer-образ с Anaconda WebUI, брендингом и `%post`-интеграцией;
- `iso.yaml` — метка ISO, `inst.webui` и пункты GRUB: установка и `Zarya OS Recovery (live shell)` (rescue shell);
- `recovery/` — копии `zarya-backup` и `zarya-restore` для live-окружения (синхронизировать с `image/files/usr/bin/`);
- `live-dracut.conf` — live-модули dracut (`dmsquash-live`, `livenet`);
- `policy.json` — разрешает локальный `containers-storage` для офлайн-payload (сеть по-прежнему не разрешена этим файлом);
- `boot-integrate.sh` — интеграция ранее установленных BLS-Linux-систем и Windows Boot Manager в меню загрузки;
- `uefi-boot-order.sh` — после установки ставит UEFI-запись установленной системы первой в BootOrder и задаёт BootNext (kickstart `%post --nochroot`);
- `branding/os-release` — отображаемое имя Zarya OS для WebUI; машинные `ID=fedora`/`VERSION_ID=45` сохраняются для выбора профиля Anaconda;
- `branding/branding.css`, `branding/logo.png`, `branding/make_logo.py` — фирменный значок, заголовок, палитра и скрытие чужого QR-блока;
- `branding/patch-webui.py` — замена видимых строк Fedora в основном бандле и каталогах переводов Anaconda WebUI.

`/usr/share/anaconda/interactive-defaults.ks` генерируется в Containerfile из `ARG CONTAINER_NAME` и `boot-integrate.sh`:

```
bootc --source-imgref containers-storage:10.10.0.1:5000/zarya-os:0.1-dev --target-imgref 10.10.0.1:5000/zarya-os:0.1-dev

%post --interpreter=/bin/bash
<содержимое boot-integrate.sh>
%end
```

`%post` выполняется в конце установки в chroot новой системы. Скрипт находит прежние BLS-Linux-системы (OSTree и обычные дистрибутивы; `/boot` внутри корня или отдельным разделом): копирует их ядро и initramfs в новый `/boot` и добавляет пункты GRUB через `/boot/grub2/custom.cfg`. Для Windows Boot Manager (`EFI/Microsoft/Boot/bootmgfw.efi`) на ESP добавляется пункт `chainloader`. Новая система остаётся первой записью и загрузкой по умолчанию; при наличии старых записей меню показывается 10 секунд. Не поддержаны классические Linux без BLS (Debian/Ubuntu) и legacy BIOS; Windows-цепочка реализована, но на реальной Windows не проверялась.

Верхний слой live-оверлея находится на tmpfs `/run` (~20% RAM). На машинах с 4 ГБ RAM этого мало для временных файлов импорта `bootc`, поэтому `%pre` расширяет `/run` до 3 ГиБ (нужен zram/swap; в live он есть).

Установщик не требует сети для установки: payload встроен в ISO, шаг Network можно пропустить (`No networks found` → Next). Сеть нужна только для отправки отчёта об ошибке и последующих обновлений. В c4 в installer-образ добавлены `iwlwifi-mvm-firmware` и `wireless-regdb`; на реальном Wi-Fi-железе это ещё не проверялось. Начиная с c8 пакеты `openh264` и `mozilla-openh264` исключены из образа установщика: они раздаются только через Cisco CDN, который при сборке c8 отвечал HTTP 403. Kiosk-Firefox установщика не нуждается в H.264; целевой образ Zarya OS это не затрагивает.

## Сборка на builder

Контекст сборки — каталог `image/installer-anaconda/` на builder (например, `~/zarya-build/installer-anaconda`).

```sh
sudo podman build -t localhost/zarya-installer-env:c8 -f installer-anaconda/Containerfile installer-anaconda
sudo image-builder build generic-iso \
  --bootc-ref localhost/zarya-installer-env:c8 \
  --bootc-installer-payload-ref 10.10.0.1:5000/zarya-os:0.1-dev \
  --bootc-default-fs xfs \
  --output-dir /home/zarya/zarya-build/iso-anaconda-c8
```

### c9: тонкий слой поверх c8

При сборке c9 базовый образ `quay.io/fedora/fedora-bootc:45` отсутствовал в локальном хранилище builder, поэтому installer-образ c9 собран как слой поверх проверенного c8 (`localhost/zarya-installer-env:c8`). В него добавлены `zarya-backup`, `zarya-restore`, обновлённые `iso.yaml` (пункт `Zarya OS Recovery (live shell)`) и `branding/os-release`:

```sh
cat > Containerfile.c9 <<'EOF'
FROM localhost/zarya-installer-env:c8
COPY iso.yaml /usr/lib/image-builder/bootc/iso.yaml
COPY recovery/zarya-backup /usr/bin/zarya-backup
COPY recovery/zarya-restore /usr/bin/zarya-restore
COPY branding/os-release /usr/lib/os-release
RUN chmod 0755 /usr/bin/zarya-backup /usr/bin/zarya-restore
LABEL org.opencontainers.image.title="Zarya OS 0.1 graphical installer environment" \
      org.opencontainers.image.version="0.1-dev.41-anaconda-c9"
EOF
sudo podman build --pull=never -t localhost/zarya-installer-env:c9 -f Containerfile.c9 .
sudo image-builder build generic-iso \
  --bootc-ref localhost/zarya-installer-env:c9 \
  --bootc-installer-payload-ref 10.10.0.1:5000/zarya-os:0.1-dev \
  --bootc-default-fs xfs \
  --output-dir /home/zarya/zarya-build/iso-anaconda-c9
```

`Containerfile` в репозитории обновлён для полной пересборки c9 с нуля; тонкий слой использован, чтобы не тянуть плавающий тег базового образа заново. Каталог `recovery/` содержит копии `image/files/usr/bin/zarya-backup` и `zarya-restore`; при изменении команд их нужно синхронизировать.

Собранные прототипы:

- **a1** — первый GUI-прототип: `zarya-os-0.1-dev.33-anaconda-a1-x86_64.iso`, SHA-256 `975f7a63146e2ab710eda495f7f31ab86db359be96f92f7e4787f2f2eeea41dd`; в интерфейсе был брендинг Fedora;
- **b1** — брендинг Zarya OS: `zarya-os-0.1-dev.33-anaconda-b1-x86_64.iso`, SHA-256 `e4942853ed52e7c3bbb579775075e6461eac20a613f443ef7ecea7698d10414c`;
- **c1** — тёмная фирменная шапка, сброс фильтра логотипа, скрытие QR и `%post`-интеграция загрузчика; чистая установка и брендинг проверены, но автоматический `%post` в этом ISO упал на remount `/boot` в целевом chroot. Исправленный `boot-integrate.sh` в исходниках проверен вручную в целевом chroot.
- **c2** — исправленный `boot-integrate.sh` и автоматическая интеграция: ISO `zarya-os-0.1-dev.33-anaconda-c2-x86_64.iso` (4 702 605 312 байт, SHA-256 `a13362658d2fd416b3ec63577372cccc800cfee816bd984980aae282cb127f10`); на чистой установке 2026-12-30 автоматический `%post` добавил старую v33 в меню GRUB, новая запись осталась первой и выбранной по умолчанию, обе системы загружаются.
- **c3** — `boot-integrate.sh` расширен на любые BLS-Linux (OSTree и обычные) и Windows UEFI chainload: ISO `zarya-os-0.1-dev.33-anaconda-c3-x86_64.iso` (4 702 605 312 байт, SHA-256 `2da70376e422c649e793c6bb0d85d1f33986ed1328ad0b77d5822c688c59d59e`); на чистой установке 2026-12-30 автоматический `%post` добавил v33 и Fedora Cloud 45 на втором диске (`integrated 2 menu entry(ies)`), все три системы загружаются; Windows-цепочка и отдельный `/boot` не проверены на реальных системах.
- **c4** — в installer-образ добавлены `iwlwifi-mvm-firmware` и `wireless-regdb` (Wi-Fi-прошивка Intel; остальные вендоры уже были; в целевом образе Zarya OS обе пакета есть): ISO `zarya-os-0.1-dev.33-anaconda-c4-x86_64.iso` (4 756 070 400 байт, SHA-256 `20ec83b29efd65ca5f7b6539b7cd283d65a76b8f69ec8ac1187d37f25760791f`). ISO c4 загружен без сети до Welcome; офлайн-установка и запуск без сети проверены на c3; Wi-Fi на реальном железе не проверен.
- **c5** — в kickstart добавлен `%pre`, расширяющий tmpfs `/run` (верхний слой live-оверлея) до 3 ГиБ на машинах с малым объёмом RAM; это исправляет сбой `bootc` с `write /var/tmp/container_images_…: no space left on device` на ноутбуке с 4 ГБ RAM: ISO `zarya-os-0.1-dev.33-anaconda-c5-x86_64.iso` (4 756 070 400 байт, SHA-256 `f886f204879aaaeaa559210d34e9a99126374e217b7a0e77c52c63fc32ef1fa0`). Проверено: ВМ 4 ГБ RAM, c4 с ручным remount `/run` 3G → `Successfully installed`; live c5 автоматически показывает `/run` 3.0G; полная установка с c5 на ноутбуке ещё не проверялась.
- **c6** — добавлен `uefi-boot-order.sh` (kickstart `%post --nochroot`): после установки находит UEFI-запись установленной системы по PARTUUID целевого ESP (или создаёт её), ставит первой в BootOrder и задаёт BootNext, чтобы перезагрузка шла в установленную Zarya OS, а GRUB показывал выбор с Windows. ISO `zarya-os-0.1-dev.33-anaconda-c6-x86_64.iso` (4 756 078 592 байта, SHA-256 `ce4bb7df5d93bc45b2508417cbeed3fc0f52d5d7169ae9cafe6c7f90e77b1835`); проверено в live c6 на ВМ: скрипт создал `Boot0003 Zarya OS`, `BootOrder: 0003,0000,0001,0002`, `BootNext: 0003`, перезагрузка с подключённым ISO загрузила установленную Zarya OS; на реальном ноутбуке c6 ещё не проверялся.
- **c7** — исправлен выбор UEFI-записи в `uefi-boot-order.sh`: только загрузчик `EFI/fedora` (или `EFI/zarya`), общий fallback на `EFI/BOOT/BOOTX64.EFI` убран; payload — светлая v34. ISO `zarya-os-0.1-dev.34-anaconda-c7-x86_64.iso` (4 636 147 712 байт, SHA-256 `bc5964b54b26c7df13030b4edb98852b270d39158e3a9ed10e147c55842586bc`). Проверено 2027-01-01 в VirtualBox/UEFI: установка рядом с v33, автоматическая загрузка установленной `0.1-dev.34` после перезагрузки с подключённым ISO (BootNext), светлые Plymouth/вход/KSplash, About 0.1-dev.34. **Дефект c7:** заголовок установщика и экран успеха показывают `0.1-dev.33` из-за устаревшего `branding/os-release` в installer-образе.
- **c8** — исправлен `branding/os-release` на `0.1-dev.34`, метка `Containerfile` → `0.1-dev.34-anaconda-c8`; из образа исключены `openh264`/`mozilla-openh264` (Cisco CDN отвечал HTTP 403 при сборке). Installer-образ `b5c9212bf0a7…`; ISO `zarya-os-0.1-dev.34-anaconda-c8-x86_64.iso` (4 641 431 552 байт, SHA-256 `e2694688cb7872821fd88fd305479e51d71a47df66d62bb46e48c01cfcd485f2`) проверен 2027-01-01 в VirtualBox/UEFI полной установкой: Welcome/Review/успех — `0.1-dev.34`, автоматическая загрузка установленной v34, About 0.1-dev.34; опубликован в alpha-релизе `v0.1.0-alpha.1`.

- **c9** — тонкий слой поверх c8 (`0.1-dev.41-anaconda-c9`): в live-среду добавлены `zarya-backup` и `zarya-restore`, в `iso.yaml` — пункт `Zarya OS Recovery (live shell)` с `systemd.unit=rescue.target`; `branding/os-release` обновлён на `0.1-dev.41`. Installer-образ ID `4ff917e48748…`; ISO `bootc-fedora-45-generic-iso-x86_64.iso` — 4 614 574 080 байт, SHA-256 `8e3250168344b0ec3ad1df2b179b63fe37775281fa20af7d7830d6f2dd4f1854`; копия на хосте `work/iso-archive/zarya-os-0.1-dev.41-anaconda-c9-x86_64.iso`. Проверено 2027-01-02 в VirtualBox/UEFI: recovery-пункт открывает rescue-оболочку с `zarya-backup`/`zarya-restore` (backup и dry-run отработали), обычный пункт запускает Anaconda WebUI «Установка Zarya OS 0.1-dev.41». Полная установка с c9 и публикация не выполнялись. Доказательство: [docs/assets/stage-0.1-v41-iso-c9.txt](../../docs/assets/stage-0.1-v41-iso-c9.txt).
Последние ISO также лежат на builder в `/home/zarya/zarya-build/iso-anaconda-<версия>/`.
