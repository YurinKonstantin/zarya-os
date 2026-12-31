# Образ Zarya OS

Каталог содержит описание производного bootc-образа Zarya OS на базе Fedora Kinoite 45. Текущая тестовая версия образа — `0.1-dev.33` (собран 2026-12-27). На v33 подтверждена чистая офлайн-установка с ISO `0.1-dev.33` в UEFI (встроенный payload, dev-реестр остановлен, firstboot, вход в Plasma). ISO v33 SHA-256 `429e55cfda735d8cde7ff859d1f863dd48f7fa0fa2e2b6aac42022b587472e88`.

Текущее состояние — технический прототип этапа 0.1:

- изменены `os-release`, `zarya-release`, обои и экран входа plasmalogin;
- добавлены собственная политика подписи, публичный ключ cosign и настройки локального тестового реестра; реестр работает по HTTPS с собственным dev-CA (`/etc/pki/containers/zarya-registry-ca.crt`, Containerfile копирует его в `/etc/containers/certs.d/10.10.0.1:5000/ca.crt`), `99-zarya-dev.conf` — `insecure = false`;
- мастер первого запуска plasma-setup отключён; пользователь создаётся установщиком и службой `zarya-firstboot.service`;
- добавлены `/usr/bin/zarya-installer` и `zarya-firstboot.service`; установка из подписанного контейнера на отдельный виртуальный диск и firstboot проверены; установка с чистого ISO `0.1-dev.23` на UEFI-ВМ подтверждена native-путём; требуются USB и эталонный ПК;
- включён `bootc-fetch-apply-updates.timer` (проверено `enabled` и запуском unit: авто-обновление v22 → v23 с перезагрузкой);
- в v24 замаскированы сторонние `rpm-ostree-countme`, `flatpak-add-fedora-repos`, `fedora-third-party-refresh`, `fedora-atomic-desktop-appstream-cache-refresh`, `dnf-makecache.timer`; проверено `masked`, наш таймер остаётся `enabled`;
- в v25 добавлены `/usr/bin/zarya-about` (kdialog) и `/usr/share/applications/zarya-about.desktop`: показывает Zarya OS, сборку, базу, ядро, KDE Plasma и Firefox с пометкой upstream; в v27 подтверждено GUI-окно после входа в Plasma;
- в v26 замаскированы `kmsconvt@tty1.service` и `kmsconvt@.service`; в v27 из `zarya-live-installer.service` удалён `Conflicts=display-manager.service` (ConditionKernelCommandLine пропускал сервис, но конфликт всё равно не давал plasmalogin стартовать). После v27: `graphical.target`, `plasmalogin.service` и `display-manager.service` активны автоматически, `getty@tty1`/`kmsconvt@tty1`/`autovt@tty1` неактивны. Обнаружено upstream-оформление первого входа: KDE wallpaper и Fedora Welcome Center — ещё требуют замены;
- в v28 в `org.fedoraproject.*` look-and-feel обои заменены на `ZaryaOS`, добавлен `/etc/xdg/plasma-welcomerc` с `LastSeenVersion=6.8.4` для подавления Fedora Welcome Center; проверено входом в Plasma с новым профилем (снимок в журнале);
- в v29 добавлена собственная тема Plymouth `zarya` (`/usr/share/plymouth/themes/zarya/`: ночной фон со словом Zarya OS, собственные 24 кадра анимации и 30 кадров throbber, конфиг `zarya.plymouth`), `/etc/plymouth/plymouthd.conf` переключён с upstream `bgrt` на `zarya`; тема включается в initramfs при пересборке `dracut` после `COPY files/`; `/usr/lib/bootc/kargs.d/00-zarya.toml` и `/usr/lib/bootc/install/00-zarya.toml` добавляют `rhgb quiet` при обновлении и установке, те же аргументы добавлены в `iso.yaml` для live-ISO; генератор ассетов — `tools/render-boot-assets.py`; меню GRUB остаётся текстовым интерфейсом upstream GRUB, его пункты называются Zarya OS;
- в v33 live-ISO маскирует `plasmalogin.service`/`display-manager.service` kargs (установщик остаётся на tty1), в ISO встраивается payload контейнера (`--bootc-installer-payload-ref`); `zarya-installer` при наличии локального образа в `/var/lib/containers/storage` ставит его через `bootc install to-disk --source-imgref containers-storage:… --target-imgref 10.10.0.1:5000/zarya-os:0.1-dev`, а `zarya-live-installer` в этом случае не подменяет `/var/lib/containers` scratch-каталогом; в `/etc/containers/policy.json` разрешён транспорт `containers-storage`, сетевые `docker`-источники по-прежнему требуют `sigstoreSigned`; чистая установка с ISO v33 в UEFI при остановленном dev-реестре прошла (69 слоёв, 7,39 ГБ, `Installation complete!`, firstboot и вход в Plasma); см. [решение D-029](../docs/decisions.md) и [журнал](../docs/stage-0.1-log.md);
- добавлены компоненты для `generic-iso`: `dracut-live` с `dmsquash-live`/`livenet`, GRUB EFI CD, инструменты `xorriso`/`squashfs-tools`/`isomd5sum`, `iso.yaml` с `rd.overlay=LABEL=ZARYA-OVERLAY`; `zarya-live-installer.service` запускается на tty1, `getty@tty1` замаскирован;
- live-установщик в v18 использует прямой native `bootc install to-disk` из live-системы без `podman pull`; после установки находит оставшееся смонтированным `/run/bootc/storage`, размонтирует его и записывает `firstboot.env` на XFS. Установка с чистого ISO v18 и firstboot проверены 2026-12-26;
- bind-каталог scratch-диска в `/var/lib/containers` и `STORAGE_DRIVER=vfs` остаются как диагностические/резервные варианты; оба не устраняли зависание `podman pull`;
- пакетная база, KDE Plasma, ядро и приложения пока остаются upstream-компонентами;
- образ не считается релизом 0.1 до выполнения критериев приёмки.

Сборка выполняется внутри сборочной ВМ из корня рабочей копии:

```sh
sudo podman build -t 10.10.0.1:5000/zarya-os:0.1-dev.33 -f image/Containerfile image
```

Для установки на диск предварительно проверяется наличие `bootc` в образе и выполняется `bootc install to-disk --via-loopback` по официальной схеме bootc. Результаты проверок фиксируются в [журнале этапа 0.1](../docs/stage-0.1-log.md).
