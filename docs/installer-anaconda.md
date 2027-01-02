# Графический установщик Zarya OS: прототип на Anaconda WebUI (a1–c6)

**Статус:** технический прототип a1–c9 от 2026-12-28–2027-01-02. c8 (installer `0.1-dev.34-anaconda-c8`, payload `0.1-dev.34`) полностью проверен в VirtualBox/UEFI, включая установку рядом с v33 без сети, автоматическую загрузку, светлые Plymouth/вход/KSplash и About 0.1-dev.34. **c9 (2027-01-02, D-051)** собран с payload `0.1-dev.41`: в меню GRUB добавлен `Zarya OS Recovery (live shell)` (`systemd.unit=rescue.target`), в live-среду — `zarya-backup`/`zarya-restore`. Проверено в VirtualBox/UEFI: recovery-пункт открывает root-оболочку с командами, обычный пункт запускает Anaconda WebUI «Установка Zarya OS 0.1-dev.41». Полная установка с c9, реальный ноутбук c7/c8/c9 и автоматическая загрузка после c9 ещё не проверялись; ISO c9 не опубликован. Windows-пункт GRUB, Wi-Fi в Anaconda WebUI, отдельный `/boot`, не-BLS Linux, production-ключи и полная приёмка остаются вне подтверждённого объёма.
**Связанные решения:** [D-030](decisions.md) (удобство, графический интерфейс, установка рядом с существующей ОС), D-031 (выбран инструмент), D-032 (собственный слой интеграции загрузчика), [OQ-019](open-questions.md).  
**Исходники:** [image/installer-anaconda](../image/installer-anaconda/README.md).

## Зачем

Попытка установки `0.1-dev.33` на ноутбук 2026-12-28 не прошла: пользователь увидел только текстовый мастер на tty1, а штатный `bootc install to-disk --wipe` стирает весь диск и не умеет ставить систему рядом с существующей ОС. D-030 требует удобный, интуитивно понятный графический интерфейс и сценарий dual-boot. Писать собственную графическую разметку и загрузчик с нуля долго и рискованно, поэтому для этапа 0.1 выбрана проверенная upstream-основа — **Anaconda WebUI** из Fedora bootc.

## Что сделано

- Собран отдельный installer-образ `localhost/zarya-installer-env:a1` (ID `089bd95b98f8…`, 4,77 ГБ) на базе `quay.io/fedora/fedora-bootc:45`: пакеты `anaconda`, `anaconda-install-img-deps`, `anaconda-dracut`, `cockpit-ws`, `cockpit-bridge`, `anaconda-webui`, `gnome-kiosk`, `firefox`, `mesa-dri-drivers`, `dracut-live`, инструменты ISO. Выполнены шаги, которые обычно делает lorax: пользователь `install`, `/usr/share/anaconda/interactive-defaults.ks`, `anaconda.target` по умолчанию, `autovt@ → anaconda-shell@`, `ReserveVT=2`, dracut с модулем `anaconda`. Наш текстовый `zarya-live-installer` в installer-образ не входит и остаётся только аварийным/экспертным режимом.
- В `interactive-defaults.ks` записано:
  `bootc --source-imgref containers-storage:10.10.0.1:5000/zarya-os:0.1-dev --target-imgref 10.10.0.1:5000/zarya-os:0.1-dev`.
  Политика installer-образа разрешает только `containers-storage` (без сети); целевой payload встраивается в ISO через `--bootc-installer-payload-ref`.
- Собран ISO `zarya-os-0.1-dev.33-anaconda-a1-x86_64.iso`: 4 702 564 352 байт, SHA-256 `975f7a63146e2ab710eda495f7f31ab86db359be96f92f7e4787f2f2eeea41dd`; копия на хосте — `C:\ZaryaOS-work\iso\zarya-os-0.1-dev.33-anaconda-a1-x86_64.iso`.
- ISO загружен в VirtualBox/UEFI на `zarya-test` (NVRAM сброшен, ISO подключён как DVD). Примерно через 106 с после старта открылся **графический** Anaconda WebUI: экран Welcome с выбором языка и раскладки и шагами Network → Date and time → Installation method → Storage configuration → Create Account → Review and install. Снимок: [Anaconda WebUI Welcome](assets/stage-0.1-installer-anaconda-a1-welcome.png).
- Установка не запускалась: после снимка VM была выключена, ISO отключён, загрузка возвращена на `disk`, NVRAM восстановлен. Целевой диск v33 не изменялся.

## Проверка a2 (2026-12-29): экран Destination

Тот же ISO загружен снова в VirtualBox/UEFI. Клавиатурной навигацией пройдены Welcome → Network Configuration (`enp0s3` и `enp0s8` — Connected) → Date and time (`America/Chicago` в VM) → Installation method / Destination.

На экране Destination для `ATA VBOX HARDDISK (sda) 25.8 GB` Anaconda показывает вопрос «How would you like to install?» и варианты:

- **выбранный по умолчанию «Share disk with other operating systems»** — «Keep current disk layout and use available space, to dual-boot with another OS.»; при полностью занятом диске v33 под ним показано «Not enough free space on the selected disks. To use this option, resize or remove existing partitions to free up at least 626 MB.» и неактивный чекбокс `Reclaim space (required)`;
- «Use entire disk» — «Remove all partitions on the selected devices, including existing operating systems.»;
- «Mount point assignment» — «Assign partitions to mount points. Useful for pre-configured custom layouts.»;
- ссылка «If none of the options above apply, use the storage editor to create a custom partitioning before proceeding.»

Это наблюдаемое подтверждение, что графический Anaconda предлагает сценарий установки рядом с другой ОС и редактор разметки; полное стирание диска не является единственным вариантом. Снимок: [Anaconda Destination](assets/stage-0.1-installer-anaconda-a2-destination.png).

Установка и изменение разметки не запускались: на диске сейчас установленная v33 без свободного места. После снимка VM выключена, ISO отключён, `boot1=disk`, NVRAM восстановлен, временный проброс порта удалён. Остаётся проверить реальный сценарий: свободное место или уменьшение существующего раздела, сохранность существующей ОС и появление обеих записей загрузчика.

## Проверка a3 (2026-12-29): реальная установка рядом с v33

Стенд `zarya-test`, VirtualBox/UEFI, ISO a1. Целевой диск `zarya-iso-target.vdi` был увеличен с 24 до 44 ГиБ: к существующей v33 добавилось неразмеченное место, её разделы не удалялись. Установщик запускался с ISO, загрузка с диска — позже.

Клавиатурной навигацией пройдены Welcome → Network → Date and time → Installation method / Destination → Storage configuration → Create Account → Review and install:

- на Destination для `sda` выбран **«Share disk with other operating systems»**, предупреждения о нехватке места уже не было; в Storage configuration шифрование выключено;
- на Review: `Installation type: Share disk with other operating systems`, `sda1` — biosboot, `sda2` — существующий `/boot/efi`, новые `sda4` `/boot` (ext4) и `sda5` (btrfs, `/` и `/home` в свободном месте); снимки [Destination](assets/stage-0.1-installer-anaconda-a3-destination.png) и [Review](assets/stage-0.1-installer-anaconda-a3-review.png);
- на Create Account создана локальная учётная запись с правами администратора; установка запущена кнопкой Install.

Ход установки: `Storage configuration: Completed`, `Software installation: In progress` с `Deploying image: … layers needed: 69 (7.9 GB)`, затем **`Successfully installed`**. Снимки: [прогресс](assets/stage-0.1-installer-anaconda-a3-progress.png), [успех](assets/stage-0.1-installer-anaconda-a3-success.png).

После выключения live-среды и загрузки с диска новая система поднялась: фирменный Plymouth, экран входа Zarya OS, вход под созданной в Anaconda учётной записью (Zarya Test / `zarya`), рабочий стол Plasma — [рабочий стол](assets/stage-0.1-installer-anaconda-a3-desktop.png). Это подтверждает, что сценарий `Share disk` реально устанавливает и запускает новую систему рядом с данными старой.

### Что показал загрузчик a3

В меню GRUB после установки была **только одна** запись `Zarya OS 0.1-dev.33 (ostree:0)` и пункт UEFI Firmware Settings. **Записи прежней v33 в меню не было.** При этом:

- старые разделы и данные сохранились: `sda3` (XFS, 23.5G) остался на диске, старый deployment `40a993…846.0` доступен, в нём `PRETTY_NAME="Zarya OS 0.1-dev.33"`; в `/var/home` старой системы сохранился каталог `konstantin`;
- общий раздел EFI и каталог `/boot/efi/EFI/fedora` перезаписаны новой установкой; `efibootmgr -v` показывает одну запись `Fedora`, ведущую на общий `shimx64.efi`;
- `os-prober` установлен, но вручную не находит старую OSTree-систему;
- `bootc install to-filesystem --help` (bootc 1.17.1) прямо указывает, что явный dual-boot пока не поддерживается, а `--replace alongside` заменяет загрузочное состояние; возможность сохранить разделы и данные сама по себе не добавляет старую ОС в меню.

Итог: **автоматический dual-boot в Anaconda a3 не работает** — новая система загружается, старая система и её данные целы, но в меню загрузки её нет. Это известный разрыв между «Share disk» (разметка) и `bootc` (загрузчик); A-01-02 остаётся открытым.

### Проверенный механизм восстановления меню

На тестовой ВМ вручную добавлена запись для старого deployment: ядро и initramfs v33 скопированы в новый `/boot`, запись добавлена в BLS. После этого меню показало обе системы, а выбор прежней записи загрузил именно старую установку: на экране входа пользователь `konstantin`. Снимки: [меню с прежней системой](assets/stage-0.1-installer-anaconda-a3-menu.png), [старая система](assets/stage-0.1-installer-anaconda-a3-previous-login.png).

Затем тот же результат получен без правки BLS: скрипт `boot-integrate.sh` копирует ядро и initramfs старой OSTree-системы в `/boot/zarya-previous/<UUID>/` и добавляет обычный пункт GRUB через `/boot/grub2/custom.cfg` (файл `zarya-boot.cfg`). В проверенном варианте новая запись осталась первой и выбранной по умолчанию, таймаут меню — 10 секунд, а пункт «Zarya OS 0.1-dev.33 (previous installation on sda3)» успешно загрузил старую систему. Скрипт находится в `image/installer-anaconda/boot-integrate.sh`; в ISO c1 ранняя версия была подключена как kickstart `%post`, но она не сработала из-за remount `/boot` в целевом chroot (см. раздел c1). Исправленная версия проверена вручную в целевом chroot и требует пересборки ISO.

## Брендинг b1 (2026-12-29)

Собран образ `localhost/zarya-installer-env:b1` и ISO `zarya-os-0.1-dev.33-anaconda-b1-x86_64.iso` (4 702 601 216 байт, SHA-256 `e4942853ed52e7c3bbb579775075e6461eac20a613f443ef7ecea7698d10414c`). В установщик добавлены:

- `/etc/os-release` с отображаемым именем **Zarya OS 0.1-dev.33**; машинные поля `ID=fedora` и `VERSION_ID=45` сохранены, чтобы Anaconda продолжала выбирать профиль Fedora/bootc;
- фирменный значок-солнце, тёмный вариант шапки в CSS и цветовая палитра Zarya (оранжевый акцент, тёмная ночная основа) в `branding/`;
- замена видимых строк `Fedora` в основном бандле WebUI и каталогах переводов на Zarya OS; Anaconda остаётся указана как upstream-компонент в «About»;
- скрытие QR-блока сбора отзывов, который ведёт на форум Fedora: своего канала обратной связи у Zarya OS пока нет.

В VirtualBox/UEFI ISO b1 загрузился до Welcome. Наблюдаемый результат: заголовок **«Zarya OS 0.1-dev.33 installation»**, приветствие **«Welcome. Let's install Zarya OS now.»**, фирменный значок, оранжевые кнопки и метка Pre-release — [экран Welcome b1](assets/stage-0.1-installer-anaconda-b1-welcome.png).

В b1 обнаружен визуальный дефект: шапка осталась оранжевой (её фон в WebUI задаётся не masthead, а радиальным градиентом из brand-цветов), белый заголовок на светлой части оранжевого фона имеет недостаточный контраст, а глобальный фильтр `.logo` обесцвечивает новый значок. В c1 подготовлено исправление: тёмно-синяя шапка, сброс фильтра логотипа, скрытый QR. Проверка c1 — ниже.

В b1 ещё не были проверены экран Review с operating system Zarya OS, локализация ru/en, диалог About и клавиатурная доступность всех экранов.

## c1 (2026-12-29): тёмная шапка и автоматическая интеграция загрузчика

В c1 исправлены визуальные дефекты b1 и встроена интеграция загрузчика. Проверка автоматического `%post` в ISO c1 выявила ошибку remount, описанную ниже.

- тёмно-синяя шапка с градиентом «ночное небо → рассвет» вместо оранжевого радиального градиента WebUI; заголовок белый на тёмном фоне;
- сброшен глобальный фильтр `.logo`, который обесцвечивал фирменный значок;
- скрыт QR-блок сбора отзывов на форум Fedora (`.feedback-section`);
- `boot-integrate.sh` подключён в `interactive-defaults.ks` как `%post`; при установке рядом с прежней OSTree-системой он должен добавить её в `/boot/grub2/custom.cfg`.

ISO c1: `zarya-os-0.1-dev.33-anaconda-c1-x86_64.iso`, 4 702 605 312 байт, SHA-256 `e6d5ae64c93b3a86f7bcd637d96beffefdec6b0f321d358768c4403ff102ba75`.

В VirtualBox/UEFI на c1 подтверждено:

- Welcome: тёмная фирменная шапка, читаемый белый заголовок **«Zarya OS 0.1-dev.33 installation»**, фирменный значок, приветствие **«Welcome. Let's install Zarya OS now.»** — [экран c1](assets/stage-0.1-installer-anaconda-c1-welcome.png);
- Destination: на диске 47.2 GB (VDI увеличен до 44 ГиБ) выбран сценарий **Share disk with other operating systems**, предупреждения о нехватке места нет;
- Review: **`Operating system: Zarya OS 0.1-dev.33`**, пользователь Zarya Test, тип установки `Share disk with other operating systems` — [Review c1](assets/stage-0.1-installer-anaconda-c1-review.png).

**Чистая установка c1.** После удаления прерванной попытки и повторной установки c1 в UEFI Anaconda сообщила `Successfully installed`; на экране успеха — «To begin using Zarya OS 0.1-dev.33, reboot your system.», QR-блок скрыт — [снимок](assets/stage-0.1-installer-anaconda-c1-success.png). Новая система загрузилась до экрана входа и показала пользователя Zarya Test — [снимок](assets/stage-0.1-installer-anaconda-c1-installed-login.png).

**Автоматический `%post` в ISO c1 не сработал.** Скрипт запустился (в целевом `/var/log/zarya-boot-integrate.log` есть `start`), но `mount -o remount,rw /boot` внутри chroot не смог найти UUID раздела из `/etc/fstab`; `/boot` в этот момент был смонтирован только для чтения, поэтому скрипт завершился с `cannot make /boot writable, skipping` и файлы `custom.cfg`/`zarya-boot.cfg` не создал. Дополнительно выяснилось, что в целевом chroot нет `/dev/sda*` и `/dev/fd`, а udev-база недоступна.

**Исправление проверено в том же целевом chroot.** `boot-integrate.sh` в репозитории исправлен: remount по реальному устройству из `findmnt`, доступ к устройствам через `/proc/1/root/dev/*`, определение ФС/UUID через `blkid`, проверка занятости через `findmnt -S`, отказ от process substitution, безопасная очистка только пустых каталогов. Скрипт вручную запущен внутри `/var/mnt/sysroot` установленной c1 и добавил старую систему (`added /dev/sda3 entry…`, `integrated 1 menu entry(ies)`).

После выключения live-среды и загрузки установленного диска меню GRUB показало новую запись выбранной по умолчанию, UEFI Firmware Settings и «Zarya OS 0.1-dev.33 (previous installation on sda3)» — [меню](assets/stage-0.1-installer-anaconda-c1-boot-menu.png). Новая система загрузилась до экрана входа Zarya Test; выбор старого пункта загрузил прежнюю v33 под пользователем konstantin — [старая система](assets/stage-0.1-installer-anaconda-c1-previous-login.png). Это подтверждает работу интеграции на целевом диске свежей установки Anaconda, но **не** автоматическое выполнение исправленного `%post`: для этого нужна новая сборка ISO (c2) с исправленным скриптом и повторная чистая установка. ISO c1 содержал раннюю версию скрипта и автоматическую интеграцию не выполнял; файл ISO c1 не сохраняется, результат зафиксирован в журнале. Исправление проверено в c2/c3 (см. ниже). Подход закреплён решением D-032.

## c2 (2026-12-30): автоматический `%post` проверен

После исправления `boot-integrate.sh` пересобран installer-образ `localhost/zarya-installer-env:c2` (ID `cea79a145241…`) и ISO `zarya-os-0.1-dev.33-anaconda-c2-x86_64.iso`: 4 702 605 312 байт, SHA-256 `a13362658d2fd416b3ec63577372cccc800cfee816bd984980aae282cb127f10`. В ISO проверено, что скрипт внутри совпадает с исправленным по SHA-256 `107793cc0f7c47fdd5374e95a85dfcffaaf91dad3d20585916a8f992998942a3`, а kickstart снова разобран pykickstart (один `%post`, `inChroot=True`, `/bin/bash`).

**Чистая установка c2 в VirtualBox/UEFI.** С целевого диска удалены только разделы c1 (`sda4`, `sda5`); старая v33 на `sda3` сохранена. Пройдены Welcome → Network → Date and time → Destination (`Share disk with other operating systems`) → Storage configuration → Create Account (Zarya Test / ztest) → Review. Review показал `Operating system: Zarya OS 0.1-dev.33`, разметку с новыми `sda4` ext4 `/boot` (UUID `625250ad-5ebc-45df-816e-0c7fe2dd7f31`) и `sda5` btrfs `/`, `/home` (UUID `9dd6d808-b236-4d6d-82d7-0d749ced7175`) — [Review c2](assets/stage-0.1-installer-anaconda-c2-review.png). Установка завершилась `Successfully installed` — [успех c2](assets/stage-0.1-installer-anaconda-c2-success.png).

**Автоматический `%post` выполнился без ручного вмешательства.** В целевом `/var/log/zarya-boot-integrate.log` записано:

```text
zarya-boot-integrate: start
zarya-boot-integrate: remounted /boot read-write via /proc/1/root/dev/sda4
zarya-boot-integrate: added /dev/sda3 entry: Zarya OS 0.1-dev.33 (previous installation on sda3)
zarya-boot-integrate: integrated 1 menu entry(ies); /boot/grub2/zarya-boot.cfg is in place
```

Созданы `/boot/grub2/custom.cfg` (`source $prefix/zarya-boot.cfg`) и `/boot/grub2/zarya-boot.cfg`; ядро и initramfs v33 скопированы в `/boot/zarya-previous/01720195-57b3-475e-ab3a-f442f01fdf4b/`. Запись старой системы использует UUID нового `/boot` (`625250ad…`) и `root=UUID=01720195-57b3-475e-ab3a-f442f01fdf4b` старой v33.

После выключения live-среды и загрузки установленного диска меню GRUB (таймаут 10 с) показало:

- `*Zarya OS 0.1-dev.33 (ostree:0)` — новая запись, выбранная по умолчанию;
- `UEFI Firmware Settings`;
- `Zarya OS 0.1-dev.33 (previous installation on sda3)` — [меню c2](assets/stage-0.1-installer-anaconda-c2-boot-menu.png).

Загрузка по умолчанию дошла до экрана входа с пользователем **Zarya Test** — [вход новой системы](assets/stage-0.1-installer-anaconda-c2-installed-login.png). Выбор третьего пункта ([выбранный пункт](assets/stage-0.1-installer-anaconda-c2-menu-previous-selected.png)) загрузил старую v33 до экрана входа пользователя **konstantin** — [вход старой системы](assets/stage-0.1-installer-anaconda-c2-previous-login.png). Старый раздел `sda3` не форматировался установщиком.

После проверки `zarya-test` выключена, ISO отключён, `boot1=disk`; NVRAM текущего состояния сохранён в `work/vm/backup/zarya-test-c2-postinstall.nvram`.

## c3 (2026-12-30): обычный Linux и Windows в меню

`boot-integrate.sh` расширен: теперь он находит не только прежние OSTree-развёртывания, но и любые BLS-системы (OSTree или обычный Linux), у которых `/boot` находится внутри корня или на отдельном разделе; для каждой записи копируется своё ядро и initramfs, а параметры ядра (включая `root=`, `rootflags=`, `ostree=`) сохраняются. Для Windows Boot Manager (`EFI/Microsoft/Boot/bootmgfw.efi`) на общем или другом ESP добавляется пункт GRUB с `chainloader`.

ISO c3: `zarya-os-0.1-dev.33-anaconda-c3-x86_64.iso`, 4 702 605 312 байт, SHA-256 `2da70376e422c649e793c6bb0d85d1f33986ed1328ad0b77d5822c688c59d59e`. В образе проверены SHA-256 скрипта `138a447586a5b3d48dfc4aa22795047346a2ff2ac5f96d136848815f3bc0a030` и разбор kickstart (один `%post`, `inChroot=True`, `/bin/bash`).

**Стенд.** Кроме целевого диска (v33 на `sda3`) к `zarya-test` подключён второй диск с обычным Linux — **Fedora Cloud Base Generic 45** (`fedora-cloud-test.vdi`, 5 ГиБ; образ `Fedora-Cloud-Base-Generic-45-1.4.x86_64.qcow2`, SHA-256 `50bdc5e70f6a24f540932d15411c1c6ae9fcfa40fb990d876d83c5cc823b2ad0`). У Fedora Cloud `/boot` находится внутри btrfs-корня (`sdb3`), BLS-запись использует `root=UUID=89f8a76e-bfd7-4e60-89f8-b1769a33429a rootflags=subvol=root`. Диск горячо подключён после выбора Destination и до запуска установки, чтобы Anaconda настраивала только `sda`.

**Чистая установка c3.** Удалены только разделы c2 (`sda4`/`sda5`), v33 сохранена. Пройдены те же шаги мастера; Review снова показал `Operating system: Zarya OS 0.1-dev.33` и только `sda`, установка завершилась `Successfully installed` — [успех c3](assets/stage-0.1-installer-anaconda-c3-success.png). Разделы Fedora (`sdb1`…`sdb3`) не изменялись.

**Автоматический `%post` добавил две записи** (журнал `/var/log/zarya-boot-integrate.log`):

```text
zarya-boot-integrate: start
zarya-boot-integrate: remounted /boot read-write via /proc/1/root/dev/sda4
zarya-boot-integrate: added /dev/sda3 entry: Zarya OS 0.1-dev.33 (previous installation on sda3)
zarya-boot-integrate: added /dev/sdb3 entry: Fedora Linux (7.2.11-300.fc45.x86_64) 45 (Cloud Edition) (previous installation on sdb3)
zarya-boot-integrate: integrated 2 menu entry(ies); /boot/grub2/zarya-boot.cfg is in place
```

В новый `/boot` скопированы ядро и initramfs обеих систем (`/boot/zarya-previous/01720195-…/` для v33 и `/boot/zarya-previous/89f8a76e-…/` для Fedora Cloud). Запись Fedora использует её исходные параметры: `no_timer_check console=tty1 console=ttyS0,115200n8 systemd.firstboot=off root=UUID=89f8a76e-… rootflags=subvol=root`.

**Меню GRUB после загрузки установленного диска** (таймаут 10 с):

- `*Zarya OS 0.1-dev.33 (ostree:0)` — по умолчанию;
- `UEFI Firmware Settings`;
- `Zarya OS 0.1-dev.33 (previous installation on sda3)`;
- `Fedora Linux (7.2.11-300.fc45.x86_64) 45 (Cloud Edition) (previous installation on sdb3)` — [меню c3](assets/stage-0.1-installer-anaconda-c3-boot-menu.png).

Проверена загрузка всех трёх систем: новая Zarya OS дошла до входа **Zarya Test** — [вход](assets/stage-0.1-installer-anaconda-c3-installed-login.png); пункт v33 — до входа **konstantin** — [v33](assets/stage-0.1-installer-anaconda-c3-v33-login.png); пункт Fedora — до текстового входа `Fedora Linux 45 (Cloud Edition)` с ядром 7.2.11-300.fc45 — [Fedora](assets/stage-0.1-installer-anaconda-c3-fedora-login.png). Выбранные пункты: [v33](assets/stage-0.1-installer-anaconda-c3-menu-v33-selected.png), [Fedora](assets/stage-0.1-installer-anaconda-c3-menu-fedora-selected.png).

**Windows.** Обнаружение `EFI/Microsoft/Boot/bootmgfw.efi` на общем ESP (`/boot/efi`) или на другом ESP, пункт `chainloader` и запись в том же `zarya-boot.cfg` реализованы, но реальной установки Windows в тестовой среде нет — загрузка Windows не проверялась. Отдельный `/boot` BLS-системы также реализован, но на реальной системе с отдельным `/boot` пока не проверялся. Классические Linux без BLS (Debian/Ubuntu с grub.cfg) не поддерживаются.

После проверки `zarya-test` выключена, ISO отключён, `boot1=disk`, диск Fedora Cloud оставлен подключённым; NVRAM сохранён в `work/vm/backup/zarya-test-c3-postinstall.nvram`.

## c4 (2026-12-30): Wi-Fi-прошивка Intel и офлайн-проверка

В installer-образе не хватало `iwlwifi-mvm-firmware` и `wireless-regdb`: `NetworkManager-wifi`, `wpa_supplicant` и прошивки других вендоров (Atheros, Broadcom, MediaTek, Realtek) уже присутствовали. В целевом образе Zarya OS эти два пакета уже есть. В Containerfile установщика добавлены `iwlwifi-mvm-firmware` и `wireless-regdb`; собран образ `localhost/zarya-installer-env:c4` (ID `8eef2520822f…`) и ISO c4.

ISO c4: `zarya-os-0.1-dev.33-anaconda-c4-x86_64.iso`, 4 756 070 400 байт, SHA-256 `20ec83b29efd65ca5f7b6539b7cd283d65a76b8f69ec8ac1187d37f25760791f`. В образе проверено: установлены `iwlwifi-mvm-firmware-20261124-1.fc45`, `wireless-regdb-2026.09.03-1.fc45`, `NetworkManager-wifi`, `wpa_supplicant`; присутствуют `/usr/lib/firmware/iwlwifi-*.ucode.xz`; `boot-integrate.sh` не изменён (SHA-256 `138a4475…a030`), kickstart разбирается (один `%post`, `inChroot=True`, `/bin/bash`). ISO c4 загружен в VirtualBox/UEFI без сетевых адаптеров и без диска Fedora до Welcome — [снимок](assets/stage-0.1-installer-anaconda-c4-welcome-offline.png).

**Офлайн-установка (проверена на ISO c3 — том же коде установщика без двух добавленных прошивок).** У `zarya-test` отключены оба сетевых адаптера (`nic1=none`, `nic2=none`), диск Fedora отключён; удалены только разделы c3 `sda4`/`sda5`, v33 сохранена. Шаг Network показывает «No networks found» и «No interface selected», кнопка Next активна — [снимок](assets/stage-0.1-installer-anaconda-c3-offline-network.png). Пройдены Date and time → Destination (`Share disk with other operating systems`) → Storage configuration → Create Account → Review — [Review](assets/stage-0.1-installer-anaconda-c3-offline-review.png) → Install. Установка завершилась `Successfully installed` — [успех](assets/stage-0.1-installer-anaconda-c3-offline-success.png); автоматический `%post` сработал: `added /dev/sda3 entry: Zarya OS 0.1-dev.33 (previous installation on sda3)`, `integrated 1 menu entry(ies)` — [лог](assets/stage-0.1-installer-anaconda-c3-offline-post-log.png). После загрузки установленного диска (сеть всё ещё отсутствует) меню GRUB показывает новую запись и v33 — [меню](assets/stage-0.1-installer-anaconda-c3-offline-menu.png); система дошла до входа **Zarya Test** — [вход](assets/stage-0.1-installer-anaconda-c3-offline-login.png), после входа паролем открылся рабочий стол Plasma — [рабочий стол](assets/stage-0.1-installer-anaconda-c3-offline-desktop.png). Сеть для установки и запуска не требовалась.

**Реальный ноутбук (2026-12-30).** Первая попытка установки на ноутбук завершилась экраном Anaconda «Сбой установки. Установка не может быть продолжена из-за критической ошибки. Сеть недоступна. Настройте сеть, чтобы сообщить о проблеме.» Строка про сеть относится только к отправке отчёта об ошибке; причина критической ошибки по фото не определяется — нужны логи live-среды (`/tmp/anaconda.log`, `/tmp/storage.log`, `/tmp/packaging.log`, `/tmp/anaconda-webui.log`, `journalctl -b`). Wi-Fi в установщике не отображался; обнаружено отсутствие Intel-прошивки в installer-образе (исправлено в c4), но Wi-Fi на реальном железе и установка именно с c4 ещё не проверялись.

Стенд после проверок: `zarya-test` выключена, ISO отключён, загрузка с `disk`, сеть ВМ восстановлена (`nic1=nat`, `nic2=intnet`), диск Fedora отключён; на целевом диске v33 и c3, установленная офлайн (в меню новая Zarya OS по умолчанию и v33); NVRAM — `work/vm/backup/zarya-test-c3-offline.nvram`.

## c5 (2026-12-30): исправление установки на машинах с 4 ГБ RAM

**Причина сбоя на ноутбуке (по логам live-среды).** Фото экрана Anaconda с критической ошибкой и логи tty2/`tail` показали:
- `check_memory(): total=3907` — на ноутбуке 4 ГБ RAM;
- `PayloadInstallationError: bootc installation failed`: `error: Installing to filesystem: Creating ostree deployment: Pulling: Importing: Unecapsulating base: failed to invoke method GetRawGlob: write /var/tmp/container_images_3643484643: no space left on device`;
- `lsblk`: целевой `nvme0n1` 223.6 ГБ; Windows NTFS 128.7 ГБ сохранён, созданы `nvme0n1p5` 2 ГБ ext4 `/boot` и `nvme0n1p6` 91.8 ГБ btrfs `/`/`/home` — на целевом диске места достаточно;
- NetworkManager в live видел `eno1` и `wlo1` — Wi-Fi-адаптер и его драйвер/прошивка были распознаны; значит отсутствие Wi-Fi на экране Network — вопрос Anaconda WebUI, а не отсутствия драйвера.

В live-среде Zarya OS (как и Fedora Live) корень — overlayfs; его верхний слой `/run/overlayfs` лежит на tmpfs `/run`, который systemd монтирует размером ~20% RAM (на 4 ГБ это 776 МБ). `bootc` при импорте OCI-образа пишет временные файлы в `/var/tmp` этого overlay и упирается в лимит tmpfs. На ВМ с 8 ГБ RAM `/run` ~1.6 ГБ, и установка проходит.

**Исправление.** В `interactive-defaults.ks` добавлен kickstart `%pre` (inChroot=False): если размер `/run` меньше 3 ГиБ, он перемонтируется с `size=3G` (`mount -o remount,size=3G /run`). tmpfs выделяет память только по мере записи; при 4 ГБ RAM используются zram/swap (в live на ноутбуке и ВМ zram ~3.8 ГБ). Проверено:
- ВМ `zarya-test` с 4 ГБ RAM, ISO c4, ручной `mount -o remount,size=3G /run` перед установкой: `Successfully installed`, `%post` добавил v33 (`added /dev/sda3 entry`, `integrated 1 menu entry(ies)`), установленная система загрузилась до входа Zarya Test — [успех](assets/stage-0.1-installer-anaconda-c4-lowram-success.png), [вход](assets/stage-0.1-installer-anaconda-c4-lowram-installed-login.png).
- ISO c5 (с `%pre`): в live при 4 ГБ RAM `df -h / /run` автоматически показывает 3.0G (без ручного вмешательства) — [снимок](assets/stage-0.1-installer-anaconda-c5-lowram-run.png). pykickstart: `%pre` (inChroot=False, `/bin/bash`) + `%post` (inChroot=True, `/bin/bash`).
- Полная установка именно с c5 на 4 ГБ RAM не повторялась; механизм проверен на c4 с тем же изменением вручную, c5 выполняет его автоматически.

ISO c5: `zarya-os-0.1-dev.33-anaconda-c5-x86_64.iso`, 4 756 070 400 байт, SHA-256 `f886f204879aaaeaa559210d34e9a99126374e217b7a0e77c52c63fc32ef1fa0`. Образ `localhost/zarya-installer-env:c5` (ID `9cf72bc9840b…`); `iwlwifi-mvm-firmware` и `wireless-regdb` сохранены, `boot-integrate.sh` без изменений.

**Ограничения c5.** Машины с 2 ГБ RAM не проверялись; на 4 ГБ RAM нужен включённый zram/swap (в live он есть). Wi-Fi в Anaconda WebUI не показан, хотя `wlo1` виден NetworkManager; установка теперь не зависит от сети (Network можно пропустить, офлайн-установка подтверждена на c3). Для установки на ноутбук нужно записать c5 на флешку.

## c6 (2026-12-31): автоматический выбор загрузки после установки

**Проблема на ноутбуке после установки c5.** После `Successfully installed` и перезагрузки с вставленной установочной флешкой снова открывался установщик; если флешку вынуть — сразу загружалась Windows без меню выбора ОС. Причина: UEFI-загрузка оставалась в прежнем порядке — установочная флешка и Windows Boot Manager стояли раньше новой записи `Fedora`, созданной bootc; `BootNext` не задавался. Поэтому установленный GRUB Zarya (с пунктом Windows Boot Manager, который добавляет `boot-integrate.sh` в `zarya-boot.cfg`) никогда не запускался.

**Исправление.** Добавлен `image/installer-anaconda/uefi-boot-order.sh`, выполняемый как kickstart `%post --nochroot` в live-среде после установки. Он находит целевой ESP по смонтированным путям (`/mnt/sysimage/boot/efi`, `/var/mnt/sysroot/boot/efi` и др.), а если они уже размонтированы — сканирует vfat-разделы, пропуская диск live-носителя, и ищет `EFI/fedora/shimx64.efi`. Затем по PARTUUID целевого ESP находит в `efibootmgr -v` запись установленной системы (не только по метке, чтобы не перепутать с флешкой), при отсутствии создаёт `Zarya OS` с загрузчиком `\EFI\fedora\shimx64.efi`, переносит эту запись в начало `BootOrder` (остальные сохраняются) и задаёт `BootNext` на неё. Журнал пишется в `/var/log/zarya-uefi-boot-order.log` установленной системы (если доступен) и `/tmp/zarya-uefi-boot-order.log`.

**Проверка на ВМ.** В live c6 при очищенном NVRAM скрипт сам нашёл `/dev/sda2` по `EFI/fedora`, создал `Boot0003 Zarya OS` → `HD(2,GPT,967d1067…)/\EFI\fedora\shimx64.efi`, установил `BootOrder: 0003,0000,0001,0002` и `BootNext: 0003`; повторный запуск дубля не создал. После `systemctl reboot` **с подключённым ISO c6** загрузилась установленная Zarya OS (экран входа), а не установщик — [снимок](assets/stage-0.1-installer-anaconda-c6-bootnext-verify.png). Аналогично проверен вариант с уже существующей записью `Fedora`: скрипт нашёл её по PARTUUID и переставил. Автоматическое выполнение `%post --nochroot` внутри реального Anaconda и работа c6 на ноутбуке ещё не проверялись; полная установка с c6 в ВМ не повторялась.

ISO c6: `zarya-os-0.1-dev.33-anaconda-c6-x86_64.iso`, 4 756 078 592 байта, SHA-256 `ce4bb7df5d93bc45b2508417cbeed3fc0f52d5d7169ae9cafe6c7f90e77b1835`. Образ `localhost/zarya-installer-env:c6` (ID `658fc1326e86…`). Kickstart: `%pre` (inChroot=False), `%post` (inChroot=True, `boot-integrate.sh`), `%post --nochroot` (inChroot=False, `uefi-boot-order.sh`); pykickstart: 3 скрипта.

**Для уже установленного на ноутбуке прототипа переустановка не обязательна:** загрузиться с ISO c6, на tty2 (`Ctrl+Alt+F2`, вход `root`) выполнить `bash /usr/share/anaconda/zarya-uefi-boot-order.sh` и перезагрузиться. Скрипт найдёт целевой ESP и существующую запись `Fedora`, поставит её первой и задаст BootNext; после перезагрузки должен появиться GRUB с Zarya OS и пунктом Windows Boot Manager (наличие пункта Windows зависит от `zarya-boot.cfg`, созданного при установке).

## Реальный ноутбук HP (2026-12-31): запуск через F9 и окно «О системе»

На реальном ноутбуке HP (4 ГБ RAM, диск Apacer AS2280P2 240 ГБ) установка прошла. После перезагрузки автоматическая загрузка не переключилась: с флешкой открывался установщик, без флешки — Windows. В HP Boot Manager (F9) видны записи «OS boot Manager (UEFI) — Windows Boot Manager», «— ubuntu» и «— Fedora» на одном диске и пункт «Boot From EFI File» — [снимок F9](assets/stage-0.1-laptop-f9-boot-manager.jpg). Выбор **Fedora** загрузил установленную Zarya OS. В системе открыто окно «О системе Zarya OS»: `Zarya OS: 0.1-dev.33`, `Сборка: 20261227.33`, `База: Fedora Linux 45 Kinoite (upstream)`, `Ядро: 7.3.11-300.fc45.x86_64 (upstream)`, `Рабочий стол: KDE Plasma 6.8.4 (upstream)`, `Браузер: Mozilla Firefox 162.0.2 (upstream, пока не ESR)` — [снимок About](assets/stage-0.1-laptop-about.jpg). Это подтверждает запуск и окно About на реальном оборудовании; Firefox пока не ESR.

**Почему автоматика c6 не сработала.** На ноутбуке на том же ESP/диске есть ещё запись `ubuntu`. Скрипт c6 выбирал первую запись с загрузчиком `shimx64/grubx64` по PARTUUID целевого ESP; это могла быть запись `ubuntu`, а не `Fedora`. В исходниках выбор исправлен: учитываются только записи с загрузчиком из `EFI\fedora\...` (или `EFI\zarya\...`); при отсутствии создаётся `Zarya OS` с `\EFI\fedora\shimx64.efi`; общий fallback на `EFI\BOOT\BOOTX64.EFI` убран. `bash -n` — OK, проверка на тестовых строках Windows/ubuntu/Fedora выбирает только Fedora. Для доставки исправления нужен новый ISO **c7**; он ещё не собран, последний собранный ISO — c6. На текущем ноутбуке F9→Fedora работает; чтобы не нажимать F9, можно в HP BIOS (F10 → Boot Options → OS Boot Manager) поднять Fedora выше Windows Boot Manager и ubuntu либо выполнить исправленный скрипт из будущего c7.

## c7 (2026-12-31–2027-01-01): светлая v34 и автоматическая загрузка после установки

Собран installer-образ `localhost/zarya-installer-env:c7` и ISO `/home/zarya/zarya-build/iso-anaconda-c7/bootc-fedora-45-generic-iso-x86_64.iso` — 4 636 147 712 байт, SHA-256 `bc5964b54b26c7df13030b4edb98852b270d39158e3a9ed10e147c55842586bc`; копия на хосте `C:\ZaryaOS-work\iso\zarya-os-0.1-dev.34-anaconda-c7-x86_64.iso`, хеш совпал. Сборка потребовала перезапуска builder с 12 ГБ RAM и очистки кэша image-builder; ISO-сборка заняла около 80 минут.

**Проверка в VirtualBox/UEFI (2027-01-01, 8 ГБ RAM, `zarya-test`).** Прежние sda4/sda5 удалены; c7 установлен рядом с v33 на sda3 (Share disk → used available space), без сети; установка завершилась около 00:11 (около 20 минут), на экране успеха — «Установка завершена успешно». После нажатия «Перезагрузить» с подключённым ISO прошивка сразу открыла GRUB установленной системы: `Zarya OS 0.1-dev.34 (ostree:0)` (по умолчанию), `UEFI Firmware Settings`, `Zarya OS 0.1-dev.33 (previous installation on sda3)` — автоматический `%post --nochroot` c7 сработал. Далее подтверждены светлый Plymouth (`Zarya OS / ЗАРЯ / ZARYA DESKTOP`, индикатор), светлый экран входа Zarya Login, вход пользователя Zarya Test (`ztest`), светлая KSplash, светлые обои и панель Plasma, окно «О системе Zarya OS» (0.1-dev.34, сборка 20261231.34, Zarya Kernel 7.3.11, Zarya Desktop 6.8.4, Zarya Browser 162.0.2), отдельное окно «Правовая информация Zarya OS». В Konsole: `/usr/lib/os-release` — `VERSION="0.1-dev.34"`, `PRETTY_NAME="Zarya OS 0.1-dev.34"`, `VARIANT="Zarya OS"`, `BUILD_ID="20261231.34"`; `kreadconfig6` — `LookAndFeelPackage=org.zarya.desktop`, `ColorScheme=ZaryaLight`. Снимки: [Plymouth](assets/stage-0.1-v34-plymouth.png), [GRUB](assets/stage-0.1-v34-grub-default.png), [вход](assets/stage-0.1-v34-login.png), [KSplash](assets/stage-0.1-v34-ksplash.png), [стол](assets/stage-0.1-v34-desktop.png), [About](assets/stage-0.1-v34-about.png), [правовая информация](assets/stage-0.1-v34-legal.png), [терминал](assets/stage-0.1-v34-console-check.png), [экран успеха](assets/stage-0.1-v34-installer-complete.png).

**Известный дефект c7 и исправление c8.** Заголовок установщика и экран успеха показывают `Zarya OS 0.1-dev.33`, хотя установлен payload `0.1-dev.34`: в installer-образе остался старый `branding/os-release`. Файл исправлен на `0.1-dev.34`, метка `Containerfile` поднята до `0.1-dev.34-anaconda-c8`. Сборка c8 2027-01-01 остановилась на шаге dracut; на хосте не хватает места (C: около 4,9 ГБ, D: около 1 ГБ), VDI builder'а на D: не может расти. После перезапуска builder и `fstrim` образы c8 нет; нужны свободное место на D: (или перенос VDI) и повторная сборка/проверка заголовка и Review. См. [README установщика](../image/installer-anaconda/README.md).


**c8 (2027-01-01).** После освобождения места (с согласия пользователя удалён кэш NuGet на D:; podman-хранилище builder'а пересоздано после прерванной сборки) installer-образ собран: ID `b5c9212bf0a7…`, из образа исключены пакеты openh264 (Cisco CDN отвечал HTTP 403; установщику H.264 не нужен). ISO c8 — 4 641 431 552 байт, SHA-256 `e2694688cb7872821fd88fd305479e51d71a47df66d62bb46e48c01cfcd485f2`. Проверка в VirtualBox/UEFI: Welcome — «Установка Zarya OS 0.1-dev.34», Review — «Операционная система: Zarya OS 0.1-dev.34», установка рядом с v33 успешна, успех — «Установка завершена успешно… Zarya OS 0.1-dev.34», после перезагрузки с подключённым ISO загрузилась установленная v34 (BootNext), вход `ztest`, About 0.1-dev.34. Снимки: [Welcome](assets/stage-0.1-v34-c8-welcome.png), [Review](assets/stage-0.1-v34-c8-review.png), [успех](assets/stage-0.1-v34-c8-install-success.png), [About](assets/stage-0.1-v34-c8-about.png). ISO c8 опубликован в первом alpha-релизе [v0.1.0-alpha.1](releases/v0.1.0-alpha.1.md).

## c9 (2027-01-02): recovery-пункт и инструменты восстановления в live-ISO

Installer-образ `localhost/zarya-installer-env:c9` (ID `4ff917e48748…`) собран тонким слоем поверх проверенного c8, потому что базовый `quay.io/fedora/fedora-bootc:45` отсутствовал локально. В слой добавлены `/usr/bin/zarya-backup` (3248 байт), `/usr/bin/zarya-restore` (4683 байта), обновлённые `iso.yaml` с пунктом `Zarya OS Recovery (live shell)` и `branding/os-release` → `0.1-dev.41`. Полный `Containerfile` и каталог `recovery/` обновлены для пересборки с нуля; рецепт — в [README установщика](../image/installer-anaconda/README.md).

ISO c9: `/home/zarya/zarya-build/iso-anaconda-c9/bootc-fedora-45-generic-iso-x86_64.iso` — 4 614 574 080 байт, SHA-256 `8e3250168344b0ec3ad1df2b179b63fe37775281fa20af7d7830d6f2dd4f1854`; копия на хосте `work/iso-archive/zarya-os-0.1-dev.41-anaconda-c9-x86_64.iso`, размер и хеш совпали. В итоговом grub.cfg два пункта; recovery-пункт получает общие аргументы `inst.webui` и дополнительный `systemd.unit=rescue.target`. Сборка заняла около 4,5 часа (копирование 69 слоёв payload в osbuild — 16017 с), с нефатальными предупреждениями osbuild о `/usr/local/sbin`; в логе image-builder — «Image build successful». Копии ISO c7/c8 на builder удалены для свободного места, хост-копии сохранены.

**Проверка в VirtualBox/UEFI (2027-01-02, новая ВМ без жёсткого диска).** В GRUB выбран recovery-пункт: загрузился rescue-режим и приглашение «Press Enter for system maintenance»; после Enter открылась root-оболочка `bash-5.3#`. В ней проверены `/usr/bin/zarya-backup` и `/usr/bin/zarya-restore`, `zarya-backup --output /tmp/live-home-test.tar.gz` (96 байт, 1 запись, 0 файлов для пустого `/var/home` live) и `zarya-restore --dry-run` (SHA-256 совпал, 1 запись, 0 файлов). Обычный пункт после таймера GRUB 10 с загрузил Anaconda WebUI с заголовком «Установка Zarya OS 0.1-dev.41» и экраном приветствия. Снимки: [GRUB](assets/stage-0.1-v41-c9-grub.png), [recovery](assets/stage-0.1-v41-c9-recovery.png), [Anaconda UI](assets/stage-0.1-v41-c9-install-ui.png); доказательство: [c9 ISO](assets/stage-0.1-v41-iso-c9.txt).

**Ограничения.** Полная установка из Anaconda WebUI с ISO c9 не повторялась (в ВМ не было диска); c8 установка и native-установка v34 проверены ранее. Recovery-пункт есть только в live-ISO c9, в установленной системе отдельного пункта/носителя нет. ISO c9 не опубликован (alpha.1/сайт/Яндекс Диск остаются на c8); реальный ПК, USB и Secure Boot не проверялись.

## Ограничения прототипа

- Брендинг Zarya OS в интерфейсе выполнен (заголовок, приветствие, значок, тёмная шапка, Review с `Operating system: Zarya OS 0.1-dev.34`; в c7 заголовок и экран успеха ошибочно показывали `0.1-dev.33`, в c8 исправлено и проверено), метка Pre-release и указание Anaconda как upstream-компонента сохранены. Не проверены локализация ru/en, диалог About, язык по умолчанию и клавиатурная доступность всех экранов.
- Anaconda `Share disk` реально устанавливает новую систему в свободное место и сохраняет старые разделы/данные (VM: a3, c1, c2, c3; реальный ноутбук HP 2026-12-31: установка прошла, Windows Boot Manager и ubuntu сохранились в F9). Автоматического пункта старой ОС в меню upstream не создаёт: `bootc` не поддерживает явный dual-boot. Собственный слой `boot-integrate.sh` выполняется автоматически как kickstart `%post`: в c3 он добавил v33 и Fedora Cloud 45, обе загружаются. В c4 добавлены `iwlwifi-mvm-firmware` и `wireless-regdb`; в c5 — `%pre`, расширяющий `/run` до 3 ГиБ на 4 ГБ RAM. На реальном ноутбуке Zarya OS загружается выбором Fedora в F9, окно «О системе» подтверждено 2026-12-31; автоматическое переключение загрузки не сработало: на общем ESP есть запись ubuntu, c6-скрипт выбирал любую запись с shim/grub по PARTUUID. В исходниках (метка c7, ISO не собран) выбор ограничен загрузчиком EFI/fedora. Windows-пункт в GRUB, Wi-Fi в WebUI, отдельный `/boot`, не-BLS Linux и пункт Windows не проверены.
- Не проверены уменьшение существующего раздела, откат/восстановление загрузчика после удаления или обновления старой системы, работа на реальном железе.
- ISO больше предыдущего (`4,70 млрд` байт): в него входят installer-образ с Firefox/Cockpit и payload. Это ожидаемо для прототипа.
- Сборка выполняется вручную командами из [README установщика](../image/installer-anaconda/README.md); автоматизации и CI пока нет.

## Следующие шаги

1. Проверить полную установку из Anaconda WebUI с ISO c9 (в этом проходе проверены recovery-режим и экран Welcome), затем c9 на реальном ноутбуке HP: установка, автоматическая загрузка с исправленным выбором EFI/fedora и пункт Windows Boot Manager в GRUB; проверить Wi-Fi в Anaconda WebUI, штатное обновление существующей установки, отдельный `/boot` и не-BLS Linux.
2. Проверить интеграцию на реальной Windows (UEFI) и системе с отдельным `/boot`; при необходимости добавить классические Linux без BLS и проверить откат/восстановление загрузчика.
3. Проверить ru/en, About, доступность и повторить ноутбук; затем обновить A-01-02.
