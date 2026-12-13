# Тестирование

## XCTest

```sh
zsh ./test.sh
zsh ./test.sh --filter ArchiveConfigurationTests
```

Скрипт передаёт параметры в `swift test`. SwiftPM использует кэш и рабочие файлы в `.tmp/tests`. Для интеграционных тестов нужен доступный движок 7‑Zip. При его отсутствии пропускаются сценарии, которые запускают движок. [Скрипт тестов](../../test.sh) · [Цели SwiftPM](../../Package.swift)

GitHub Actions запускает **Pull Request Tests** при открытии или повторном открытии pull request в `main` и при добавлении коммитов в него. Проверка **Swift tests** устанавливает 7‑Zip и запускает модульные и интеграционные тесты на macOS. [Конфигурация проверки](../../.github/workflows/pull-request-tests.yml)

| Набор | Покрытие |
| --- | --- |
| [ArchiveConfigurationTests](../../Tests/ArchiveConfigurationTests.swift) | Параметры форматов и команд, размеры, маски, прогресс, конфликты, история и разрешение путей для сборок и установленной копии |
| [FileUtilitiesTests](../../Tests/FileUtilitiesTests.swift) | Разрезание и сборка, контрольные суммы, сравнение, комментарии Finder и версии файлов |
| [ArchiveEngineTests](../../Tests/ArchiveEngineTests.swift) | Целостность, форматы, шифрование, многотомность, распаковка, вложенные архивы, обновление, Benchmark и запуск `.command` |
| [ApplicationWorkflowTests](../../Tests/ApplicationWorkflowTests.swift), [OperationControlTests](../../Tests/OperationControlTests.swift) | Проверка путей до переноса и управление операцией через подставной драйвер |
| [ModuleTests](../../Tests/ModuleTests.swift) | Регистрация модуля, запрос с путями, сохранение реестра, проверка манифеста и тайм-аут процесса |

## Превью SwiftUI

Откройте `Package.swift` в Xcode и выберите схему **Arc7zPreviews** с целью запуска **My Mac**. Откройте нужный Swift-файл в `Sources/Presentation` и включите **Editor → Canvas**. Если Canvas приостановлен, нажмите **Resume**.

Схема собирает слой представления в конфигурации Debug и использует встроенный процесс Xcode Previews. В каждом файле представления SwiftUI есть блок `#Preview`. Данные для окон и диалогов задаёт `PreviewFixtures`, а операции проходят через подставные адаптеры. [Конфигурация SwiftPM](../../Package.swift) · [Данные превью](../../Sources/Presentation/PreviewFixtures.swift) · [Руководство Xcode](https://developer.apple.com/documentation/xcode/adding-previews-to-your-interface-files)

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
