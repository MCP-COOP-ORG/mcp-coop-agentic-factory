# PlatformServicesTests

Проверяет системные адаптеры `PlatformServices` (`MacOSKeychainService`, `WorkspaceSystemService`, `SpeechAnalyzerService`) и мостовые контракты профиля без запуска модальных диалогов `AppKit` или обращения к реальным пользовательским ключам. Гарантирует детерминированную изоляцию `Keychain`, буфера обмена и локалей диктовки в headless-режиме.
