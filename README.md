# Meio Tooltips

Short item tooltips: the lines other addons pile at the bottom move into Blizzard's own.

For WoW Forever. Does one job: tidying item tooltips. Works alongside Pawn, RestedXP and ItemTree.

![A cloak's tooltip side by side: before, Pawn's line and RestedXP's guide header with four
guide lines at the bottom; with Meio Tooltips, four lines shorter, Pawn's score and upgrade
beside the armour and the three guides in two lines](docs/before-after.png)

## What it does

Each addon's lines go where they belong, and only when that addon is installed.

- **Pawn**: the item's score and upgrade percentage sit beside the weapon's damage, the
  armour or the last stat; its scale line hides
- **RestedXP Guides**: "Item used in guide" becomes one line, every guide named once; or
  hide those lines altogether (`rxphide`, off by default)
- **ForeverGear** and **GearQuest**: their score, gain and rank join Pawn's on the armour
  (or damage) line; their own lines and GearQuest's other-spec ranks hide
- **Forever Leveling BiS**: its boxed block becomes one plain line with the standing, score
  and upgrade (needs Meio BiS Extras' patch, see `bis` below)
- **Meionomics**: its price sits right under Sell Price
- **Blizzard's own lines**: Equip lines as "+12 Spell Power"; Soulbound, full durability and
  requirements you meet hidden; item level on gear. Off by default, a switch each: turn on
  short Equip lines with `/meiotooltips short on` or in Settings

![Whipvine Cord side by side: before, two long Equip lines for mana, healing and damage; with
short Equip lines on, "+6 Mana Per 5 Sec" and "+29 Spell Healing, +10 Spell
Damage"](docs/short-equip.png)

- **Any line you never read**: hover an item, type `/meiotooltips hide` and pick its number,
  or `/meiotooltips hide <text>`; it hides on every item
- Hold **Shift** to see the addons' own lines again

![Sporid Cape tooltip: Pawn's 123.4 +12%, ForeverGear's 92 +20 and GearQuest's #3 72 +12
on the right of the armour line](docs/gear.png)

Settings: Esc > Options > AddOns > MeioTooltips, or `/meiotooltips`. New extras start off.

## Slash commands

- `/meiotooltips`: settings
- `/meiotooltips help`: every command
- `/meiotooltips pawn on`, `fg on`, `gq on`, `rxp on`, `meio on` (or `off`): fold that
  addon's lines or leave them
- `/meiotooltips rxphide on|off`: hide RestedXP's "Item used in guide" lines (Shift shows
  them)
- `/meiotooltips short on`, `bound on`, `durability on`, `reqs on`, `level on` (or `off`):
  short Equip lines, hide Soulbound, hide full durability, hide requirements you meet, show
  item level
- `/meiotooltips hide`: over an item, its lines numbered; `hide <n>` or `hide <text>` hides
  them; `/meiotooltips unhide <n|text|all>` shows them again
- `/meiotooltips bis on|off`: Forever Leveling BiS's verdict and score as one plain line in
  place of its boxed block (Shift adds each spec). Needs the one-off patch that
  [Meio BiS Extras](https://addons.wago.io/addons/meiobisextras) installs; without it the
  block stays as it is
- `/meiotooltips reset`: back to the defaults

## Install

Use your addon manager (CurseForge, Wago), or unzip a GitHub release into
`World of Warcraft\_forever_\Interface\AddOns` and restart WoW fully.

## Feedback

Bugs, ideas or just a thumbs up: leave a comment on the CurseForge or Wago page you got it from. [GitHub issues](https://github.com/MeioNeiz/MeioTooltips/issues) are welcome too.

## More Meio addons

[Meio Trainer Compare](https://www.curseforge.com/wow/addons/trainercompare) | [Meio Next Stop](https://www.curseforge.com/wow/addons/leavebutton) | [Meio Auto Rank](https://www.curseforge.com/wow/addons/meio-autorank) | [Meio Meter Hover](https://www.curseforge.com/wow/addons/meterhover) | [Meio Map](https://addons.wago.io/addons/meiomap) | [Meio Alts](https://addons.wago.io/addons/meioalts) | [Meio DPS](https://addons.wago.io/addons/meiodps) | [Meio Nameplates](https://addons.wago.io/addons/meioplates) | [Meio Hub](https://addons.wago.io/addons/meiohub) | [Meio Pets](https://addons.wago.io/addons/meiopets) | [Meio Stats](https://addons.wago.io/addons/meiostats) | [Meio Bags](https://addons.wago.io/addons/meiobags) | [Meio Fixes](https://addons.wago.io/addons/meiofixes) | [Meio Flight Times](https://addons.wago.io/addons/meioflighttimes) | [Meio Autorun](https://addons.wago.io/addons/meioautorunturn) | [Meio Mail](https://addons.wago.io/addons/meiomail) | [Meio QoL](https://addons.wago.io/addons/meioqol) | [Meio TSM Browse](https://addons.wago.io/addons/tsmbrowse) | [Meio Shards](https://addons.wago.io/addons/meioshards) | [Meionomics](https://www.curseforge.com/wow/addons/meionomics) | [Meio Spike Check](https://addons.wago.io/addons/meiospikecheck) | [Meio BiS Extras](https://addons.wago.io/addons/meiobisextras) | [Meio Buff Thanks](https://addons.wago.io/addons/meiobuffthanks) | [Meio Flare Fixes](https://addons.wago.io/addons/meioflarefixes) | [Meio Flare Questie](https://addons.wago.io/addons/meioflarequestie) | [Meio Deaths](https://addons.wago.io/addons/meiodeaths) | [Meio Ding](https://addons.wago.io/addons/meioding) | [Meio Dungeons](https://addons.wago.io/addons/meiodungeons) | [Meio Errors](https://addons.wago.io/addons/meioerrors) | [Meio Escort](https://addons.wago.io/addons/meioescort) | [Meio Guild Race](https://addons.wago.io/addons/meioguildrace) | [Meio Quests](https://addons.wago.io/addons/meioquests) | [Meio Rares](https://addons.wago.io/addons/meiorares) | [Meio Rolls](https://addons.wago.io/addons/meiorolls)

## Licence

[MIT](LICENSE)
