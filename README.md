# Hide Addon Messages

Keeps addon messages out of your chat, for World of Warcraft (WoW Forever and retail). They wait behind one small button, sorted by importance, and you choose which kinds still show. Click the button to read them, or type `/ham` for settings.

Sorting depends on each addon's author. Until an addon sets levels, all of its messages count as Info. So ask your favorite addon authors to add levels!

## For addon authors

One line in your .toc sets the level of everything your addon prints:

```
## X-LogAs: info
```

One line before a message gives it its own level:

```diff
+ if LogAs then LogAs("critical") end
  print("MyAddon: settings disabled until you update.")
```

Players without Hide Addon Messages see no difference: the line is skipped and your message is untouched.

| Level | Use it when | Example |
|---|---|---|
| `info` | Nothing is wrong and there is nothing to do | "MyAddon 2.1 loaded. Type /myaddon for options." |
| `update` | A newer version exists and nothing is wrong | "A newer version of MyAddon is available." |
| `warning` | Something may need attention, but nothing has failed | "MyAddon is 2 releases out of date and its timers may be wrong." |
| `error` | An action just failed and the addon still works | "Could not send the waypoint." |
| `critical` | The addon stays broken until the player acts | "Settings disabled until MyAddon is updated." |

A message with no level counts as Info. One call covers a message printed as several lines. In your own print helper, call it on every line: `if LogAs then LogAs(level or "info") end`.

Report a problem or ask for something under **Issues**.
