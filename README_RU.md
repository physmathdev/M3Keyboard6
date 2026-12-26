# Material 3 Keyboard 6

Клавиатура в стиле **Material 3 Expressive** для iOS 6.0–6.1.6
(armv7 / armv7s), написанная как jailbreak-твик для MobileSubstrate.

Твик не заменяет ввод UIKit, а перерисовывает **все штатные клавиатуры
iOS 6**: русскую, английскую и любые другие языки и раскладки, цифровые
клавиатуры, а также клавиатуру **Emoji**. Поэтому работают системные
жесты, предиктивный ввод, переключение раскладок, долгое нажатие,
варианты букв, эмодзи-категории и т. д.

## Что меняется

- **Material 3 Expressive внешний вид**
  - тональные поверхности и мягкие градиенты Material You;
  - крупные скруглённые клавиши с выразительными формами;
  - отдельные акцентные цвета для Shift, Backspace, Return, Space и
    переключателей раскладки;
  - векторные иконки Shift / Backspace / глобуса / эмодзи / микрофона;
  - жирная геометрическая типографика (Avenir Next с системным fallback
    для сложных письменностей);
  - при включённом Caps/Shift заглавные буквы крупнее, строчные меньше;
    активный Shift/Caps Lock подсвечивается акцентным цветом;
    авто-заглавная буква в начале предложения размер букв не меняет;
  - фон клавиатуры с мягкими цветными «пятнами» Material 3;
  - оформленная панель подсказок и панель категорий Emoji;
  - плитки эмодзи на тональных скруглённых подложках;
  - починена сетка/фон Emoji-клавиатуры и панель категорий в светлой и
    тёмной теме.
- **Анимация нажатия** — пружинистое сжатие/отскок клавиши
  (можно отключить в настройках).
- **Смена контрастного цвета**
  - шесть акцентных палитр: **Violet, Blue, Teal, Green, Orange, Rose**;
  - **Custom Contrast Color** — цветовое колесо Hue + ползунки
    Saturation и Lightness, то есть абсолютно любой цвет: пастельный,
    яркий, тёмный или светлый;
  - **Custom Keyboard Background** — своя картинка из фотоальбома на фоне
    клавиатуры. Кнопки становятся полупрозрачными «стеклянными», поэтому
    картинка видна сквозь них, а подписи и рамки остаются читаемыми;
  - кастомный фон можно выключить одним переключателем или удалить
    кнопкой Remove Background Image;
  - **Falling Effects** — включаемые/выключаемые снежинки, которые падают
    вниз поверх клавиш, и летящие коты boykisser (GIF-анимация) под
    кнопками, на фоне клавиатуры;
  - светлая/тёмная тема: **Auto (как у клавиатуры) / Light / Dark**.
- **Настройки** в `Settings → Material 3 Keyboard 6`:
  - Enabled;
  - Expressive Press Animation;
  - Appearance (Auto / Light / Dark);
  - Accent Color;
  - Use Custom Color → Custom Color Wheel (Hue / Saturation / Lightness);
  - Use Custom Background + Choose Background Image… / Remove Background Image;
  - Falling Snowflakes / Flying Boykisser Cats.
  - Изменения применяются сразу, без respring.

## Установка

1. Скопировать `.deb` на устройство:
   `packages/com.physmath.m3keyboard6_1.0.0_iphoneos-arm.deb`.
2. Установить через Cydia / `dpkg -i`, после установки `postinst`
   перезапустит SpringBoard.
3. Для клавиатуры Emoji включите её в
   `Settings → General → Keyboard → International Keyboards → Emoji`.

Удаление:

```sh
dpkg -r com.physmath.m3keyboard6
killall -9 SpringBoard
```

## Настройки по умолчанию

| Параметр | Значение |
| --- | --- |
| Enabled | on |
| Expressive Press Animation | on |
| Appearance | Auto |
| Accent Color | Violet |

Хранятся в `/var/mobile/Library/Preferences/com.physmath.m3keyboard6.plist`.
Можно менять вручную через `defaults`/plist, после чего отправить
Darwin-уведомление `com.physmath.m3keyboard6/preferences.changed` или
перезапустить приложение.

## Сборка

```bash
./build.sh
```

Theos: `$THEOS` (по умолчанию `$HOME/TubeReplacerFix/theos`).
`rsync` в системе отсутствует, поэтому `build.sh` добавляет `bin/rsync`
в `PATH` (шим для копирования ресурсов Theos) и перепаковывает `.deb` с
`layout/Library`, `postinst`/`postrm` и бандлом настроек.

## Как это работает на iOS 6

- Хук на `-[UIKBKeyView displayLayer:]` / `-drawRect:` рисует каждую
  клавишу через `CGContext`/`UIBezierPath` и `NSString` UIKit-drawing.
  Клавиши по-прежнему создаются и обрабатываются штатным
  `UIKeyboardLayoutStar` / `UIKBKeyplaneView`, поэтому автоматически
  поддерживаются все языки, раскладки и Emoji-клавиши.
- Хук на `UIKBKeyplaneView` и `UIKBBackgroundView` рисует фон клавиатуры
  и панель подсказок.
- Хук на `UIKeyboardEmojiImageView` и `UIKeyboardEmojiPage` оформляет
  сетку эмодзи; `UIKeyboardEmojiCategoryBar` получает тональную панель.
- Хук на `-[UIKBKeyplaneView setState:forKey:]` запускает пружинистую
  анимацию нажатия.
- Смена настроек рассылается через Darwin notification, поэтому все
  процессы с UIKit (приложения, SpringBoard, Settings) обновляют
  открытые клавиатуры без respring.
