<p align="center"><img src="Media/Logo.png" alt="TmogCompetition logo" width="160"></p>

# TmogCompetition

Run transmog competitions in a party or raid. Every participant needs the addon installed.

## How it works
1. Form a group. Everyone with the addon shows up as a participant (players without it are listed under "Missing addon").
2. The **group leader** clicks **Start** to begin the competition. Optionally, **Shuffle Themes** picks a theme first
   (it pulses right after Start as a reminder).
   Then **Shuffle** puts a random participant who hasn't showcased yet on stage and opens voting; after that the button
   reads **Next participant**. A new theme makes everyone eligible again, so its first pick is a **Shuffle** again.
   Each pick runs the **player draw** for everyone: the same reel as the theme draw, spinning through the players who
   haven't showcased yet. Voting opens when it stops, and the window closes by itself a few seconds later.
3. Players vote 1-10. The window shows how many votes are still pending and who hasn't voted yet. Scores stay hidden until the round closes. You can change your vote until then.
4. The leader clicks **Close Voting**. The average score is revealed and added to the ranking.
5. Repeat until everyone has showcased, then click **Announce Winner** (highest average; ties break on vote count).

Nobody showcases twice until the leader clicks **Reset Pool**. **Reset All** clears scores too.

The ranking and winner are **per theme**. When the draw picks a new theme, the ranking, winner and shuffle pool start
fresh so everyone showcases again. Earlier themes stay in the gallery. The leader can't spin while voting is open, and is
asked to confirm before spinning away from a theme whose winner was never announced.

The ranking has a tab per category (theme) plus **Overall**. When every theme is done, the leader clicks
**Finish Competition**: the overall ranking (sum of each player's theme scores) is announced with the top 3 and shown to
everyone. The button goes back to **Start**, which begins a new competition. Turn on **Restart the round counter for each new
competition** in settings (on by default) to count rounds from 1 again. Reset All always restarts the counter.

The leader can also start a countdown with the **Countdown** buttons: **5 min**, **10 min** or **...** for a custom
length (minutes, `m:ss` or `h:mm:ss`), or `/tmogc countdown <minutes>`. The red **Stop** button stops it for everyone. Every player with the addon sees an on-screen `hh:mm:ss` timer (drag to move,
right-click to hide). It also runs `/pull <seconds>` through DBM or BigWigs, or the game countdown without them.

### Jury and viewers
- **Viewer mode** (switch under the status line, settings, or `/tmogc viewer`): each player can choose to only watch. Viewers are never picked to
  showcase and are listed as "viewer". The leader's **Viewers can vote** rule (on by default) decides if they vote.
- **Jury mode** (leader rule: switch under the status line, only shown to the leader, or the settings): only the leader and raid assistants vote (in a party, only the leader).
  The jury still showcases like everyone else; a jury member who only wants to judge turns on viewer mode.
- Rule changes apply from the next round: the voter list is fixed when a round starts.

Only the group leader can shuffle, start/close rounds, announce the winner and reset. Other clients ignore those messages from anyone else.

## Language and settings
The addon is available in English and Spanish. By default it follows the game client (`esES`/`esMX` → Spanish, anything
else → English). Click the gear icon at the top right of the main window (or `/tmogc settings`) to pick Automatic,
English or Español. The change applies instantly, no reload needed. The settings window also has the chat
announcement and auto-open options, and the **Draw style** (carousel or wheel) for the theme draw and the player draw.

### Translating
Strings live in `Locales/enUS.lua` (also the fallback) and `Locales/esES.lua`; `Locales/Locale.lua` is the lookup core.
- Keys are identifiers grouped by subsystem prefix (`CORE_`, `MAIN_`, `GALLERY_`, `DRAW_`, `EXPLORE_`, `SETTINGS_`, ...),
  so rewording the English never breaks a translation.
- Placeholders are named (`{player}`, `{round}`, `{score:.2f}`) and can be reordered freely in a translation.
  Code uses `L.KEY` for plain text and `L:Format("KEY", { player = name })` for text with placeholders.
- Multi-line text uses `[[ ]]`. Spanish addresses the player with "tú" and avoids "vosotros" (shared with `esMX`).
- A missing translation falls back to English; a missing key shows the key name.

## Commands
`/tmogc` opens or closes the window. Also: `/tmogc next | close | winner | resetpool | resetall | sync | announce | autoshow`.

- `announce`: turn chat/raid-warning announcements on or off (leader).
- `autoshow`: turn opening the window automatically when a round starts on or off.
- `viewer`: turn viewer mode on or off.
- `sync`: re-announce yourself and ask the leader for the current state.

## Notes
- State is saved (`TmogCompetitionDB`), so a `/reload` mid-competition is safe. Players who reload or join late get the current state from the leader automatically. Late joiners can vote from the next round.
- Run competitions out of combat and outside instanced content. Midnight restricts addon messages there.
- Votes travel as addon messages on the group channel. The addon UI hides scores until a round closes, but they are not encrypted.

## Protocol (prefix `TMOGC`, tab-separated)
| Message | From | Meaning |
|---|---|---|
| `HELLO ver wantReply viewer` | anyone | has the addon; `wantReply=1` asks others to reply and the leader to sync; `viewer=1` only watches |
| `VIEWER on` | anyone | turned viewer mode on (1) or off (0) |
| `RULES juryMode viewersVote` | leader | competition rules (1/0 each; also part of the sync) |
| `PING` | leader | everyone re-sends HELLO |
| `PLAYERSPIN` | leader | everyone's player draw opens and starts spinning |
| `PLAYERRESULT name jitter` | leader | picked player; every spinner slows down and stops on them (the round follows with `ROUND`; jitter is where the wheel stops inside the slice) |
| `TIMER seconds` | leader | show the hh:mm:ss countdown (0 hides it; also part of the sync) |
| `ROUND id name` | leader | new round |
| `VOTE id score` | voter | a vote |
| `CLOSE id name avg count total` | leader | official round result |
| `WINNER names avg` | leader | winner(s) |
| `RESETPOOL` / `RESETALL` | leader | resets (Reset All also restarts the round counter) |
| `FINISH names score` / `NEWCOMP restartRounds` | leader | finish (overall winner) / start a new competition |
| `STARTED` | leader | the leader pressed Start (also part of the STATE sync) |
| `TRCOUNT n` + list `TR` | leader | sync of finished themes (`@theme`, then results) |
| `STATE round phase contestant winners avg` | leader | sync header |
| `L tag id more items` | leader | chunked list (`VOTERS`, `VOTED`, `SHOWN`, `RES`) |
| `OUTFIT race sex more items` | contestant | their outfit (`slot:appearance:secondary:illusion`, chunked) |
| `THEMEADD name` / `THEMEDEL name` | leader | add / remove a theme |
| `THEMESPIN` | leader | everyone's draw opens and starts spinning |
| `THEMERESULT name jitter` | leader | picked theme; every spinner slows down and stops on it (jitter is where the wheel stops inside the slice) |
| `THEMERESET` | leader | put used themes back in the pool |
| `THEMECUR name` + lists `TPOOL`, `TUSED` | leader | theme sync for late joiners / reloads |

## Theme draw
Open it with the **Themes** button or `/tmogc themes`. Only the raid leader can add or remove themes and spin.
The draw is shown as a carousel (a vertical reel: the selected theme sits in the highlighted middle row, with one theme
above and one below) or as a wheel with one slice per theme and a pointer at the top. Each player picks the style for the
theme draw and for the player draw separately under **Draw style** in the settings; it only changes what they see.

1. The leader adds themes (type a name and press Enter or **Add**, or `/tmogc addtheme <name>`).
2. The leader clicks **Shuffle Themes** in the main window, or **Spin** in the draw window (or `/tmogc spin`). Every player's draw opens and starts spinning.
3. About 2 seconds later the leader's addon picks a random theme and sends it to everyone. Every reel slows down and stops with it in the middle,
   and the leader's client announces it in raid chat.
4. The picked theme leaves the pool and becomes the current theme (shown in the main window's title bar).
   **Reset used** puts picked themes back in the draw. Reset All does not touch themes.

## Outfit gallery
When a player goes on stage, their client reads its own outfit (hidden `DressUpModel` → `GetItemTransmogInfoList()`)
and broadcasts the appearance IDs. If they change gear or transmog while on stage, it is re-sent. Every client saves
the outfits, and players who showcased re-send theirs when someone joins late.

Open it with the **Gallery** button or `/tmogc gallery`. It opens automatically for everyone when the winner is announced.
The gallery is saved per player (not synced), so everyone keeps their own history.

- **Top tabs:** **Bookmarks**, then one tab per competition (newest first, the running one marked LIVE). A competition is
  titled with its date and starts with the first round after a Reset All. Right-click a tab to rename or remove it, or click its trash icon to delete it (bookmarks are kept).
- **Sub-tabs:** one per theme picked in that competition. Rounds are filed under the theme that was current.
  Click a theme tab's trash icon to delete that theme's transmogs (with confirmation; bookmarks are kept).
- **Cells:** outfit model (drag to rotate), rank, score and votes, 8 per page.
- **Star (top-right of each transmog):** click the grey star to bookmark the look; click the gold star to remove it.
- **Right-click a transmog:** Bookmark / Remove bookmark, Explore, Remove from gallery.
- **Explore:** lists every piece (icon, slot, item, collected or not). Hover for the item tooltip, Shift-click to link it,
  **Try on** opens the outfit in the dressing room.
- **Clear all** (competition tabs): deletes your saved competitions. Bookmarks are kept.
- **Clear bookmarks** (Bookmarks tab): deletes your bookmarks only.

How each outfit is drawn:
1. Contestant in range: their own body, wearing the outfit they showcased.
2. Out of range: the outfit on their race/sex if the client supports custom race on models.
3. Otherwise: the outfit on your character, labelled "Shown on your character".

During voting the main window shows the contestant live when they're in range, and their shared outfit otherwise.
`/tmogc outfit` re-captures and re-sends your own outfit if something went wrong.

## Code layout
Files load in the order listed in `TmogCompetition.toc`. Modules share state through the addon namespace
(`ns.TC`, `ns.UI`, ...), so they only depend on each other at runtime.

```
Locales/   Locale.lua (lookup core), enUS.lua, esES.lua
Core/      Init.lua      core object, saved-variable defaults, helpers (ns.Util)
           Group.lua     group roster and leader tracking
           Comm.lua      send queue, sync, message dispatch
           State.lua     local state changes
           Handlers.lua  core message handlers
           Queries.lua   rankings, pool and scoreboard for the UI
           Commands.lua  player and leader actions
           Events.lua    game events and slash commands
Modules/   History.lua (gallery history), Outfit.lua (outfit capture/sync), Themes.lua (theme pool and draw)
UI/        Style.lua, MainWindow.lua, Reel.lua (shared spin reel), Explore.lua, Gallery.lua,
           Wheel.lua (theme draw), PlayerDraw.lua, Timer.lua (countdown timer), Settings.lua
Media/     logo and icon
```
