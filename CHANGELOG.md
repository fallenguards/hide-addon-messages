# Changelog

## [1.0.0] - 2026-12-11

### Added
- Addon messages are sorted into five levels (Info, Update, Warning, Error, Critical), and the levels you do not want in chat wait behind one button. Warning, Error and Critical stay in chat at first, and a box on your first login lets you pick.
- The button sits above the chat's social button, shows how many messages are waiting and takes the color of the most serious one. It can also flash, show no count, or sit on the minimap. Shift-drag moves it.
- Click the button to read the hidden messages in a page over your chat, and click the page's tab to pick a level.
- Right-click the button or type `/ham` for the settings.
- Each addon can be set to By level, Always show, Hide until I log out, or Hide until I turn it back on. A message that stays in chat ends with a small crossed-out chat bubble: click it for that addon's choices.
- Addon authors set levels with `## X-LogAs:` in the .toc or `if LogAs then LogAs("warning") end` before a message. A message with no level counts as Info, and "Ask the author to add levels" gives you a ready message to send.
