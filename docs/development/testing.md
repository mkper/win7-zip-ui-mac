# Тестирование

## XCTest

```sh
zsh ./test.sh
zsh ./test.sh --filter ArchiveConfigurationTests
```

Скрипт передаёт параметры в `swift test`. SwiftPM использует кэш и рабочие файлы в `.tmp/tests`. Для интеграционных тестов нужен доступный движок 7‑Zip. При его отсутствии пропускаются сценарии, которые запускают движок. [Скрипт тестов](../../test.sh) · [Цели SwiftPM](../../Package.swift)

| Набор | Покрытие |
| --- | --- |
| [ArchiveConfigurationTests](../../Tests/ArchiveConfigurationTests.swift) | Параметры форматов и команд, размеры, маски, прогресс, конфликты, история и разрешение путей для сборок и установленной копии |
| [FileUtilitiesTests](../../Tests/FileUtilitiesTests.swift) | Разрезание и сборка, контрольные суммы, сравнение, комментарии Finder и версии файлов |
| [ArchiveEngineTests](../../Tests/ArchiveEngineTests.swift) | Целостность, форматы, шифрование, многотомность, распаковка, вложенные архивы, обновление, Benchmark и запуск `.command` |

## Проверка универсальной сборки

```sh
zsh ./build.sh universal
bundle="./out/bin/macos-universal/Архиватор 7z.app"
image="./out/bin/macos-universal/Архиватор 7z.dmg"
lipo -archs "$bundle/Contents/MacOS/Arc7z"
codesign --verify --strict --all-architectures "$bundle"
hdiutil verify "$image"
```

В списке архитектур должны присутствовать `arm64` и `x86_64`. В открытом образе проверьте, что имеется подписанный пакет приложения и ссылка **Applications**. Исполняемый файл пакета внутри образа должен совпадать с исполняемым файлом рядом с образом.

При проверке сценария установки перетащите приложение в **Программы**, запустите его и создайте тестовый архив. Настройки установленной копии сохраняются в Application Support для текущего пользователя. [Установка](../build/install.md#установка-из-dmg)
