-- MeioTooltips: folds other addons' tooltip lines into Blizzard's own.
--   Pawn: its score and upgrade % move beside the stat line, the scale line hides (Shift
--     shows it)
--   ForeverGear, GearQuest: their score, gain and rank join Pawn's beside the stat line
--   RestedXP: "Item used in guide" lines merge into as few as fit, each guide once, or hide
--   Meionomics: its verdict rows move up under Sell Price
--   Leveling BiS: its verdict as a plain line in place of its own block (adds lines, so it is
--     a post-call, not a fold)
--   Hidden lines: any line containing a text you chose (/meiotooltips hide), Shift shows them
--   Blizzard's own item lines: short Equip lines; Soulbound, Unique, full durability and met
--     requirements dropped before they are drawn (a line pre-call); Shift shows them as the
--     game wrote them
-- Runs on every Show: Blizzard shows the tooltip after all TooltipDataProcessor post-calls,
-- and Pawn shows it again after adding its trainer line. Each fold must be idempotent: once
-- applied, the line it looks for no longer matches.

local DEFAULTS = { pawn = true, fg = true, gq = true, rxp = true, rxphide = false, meio = true,
  bis = true,
  level = false, short = false, bound = false, durability = false, reqs = false }
local db = DEFAULTS

local TOOLTIPS = { "GameTooltip", "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2" }

local function Readable(text)
  return type(text) == "string" and (not canaccessvalue or canaccessvalue(text))
end

local function Number(v)
  return type(v) == "number" and (not canaccessvalue or canaccessvalue(v))
end

local function Lines(tip)
  local name = tip:GetName()
  return function(i) return _G[name .. "TextLeft" .. i], _G[name .. "TextRight" .. i] end
end

local function Hide(left, right)
  left:SetText(nil)
  if right then
    right:SetText(nil)
    right:Hide()
  end
end

-- Secret text can't even be compared to nil; it is real content, so not blank
local function Blank(text)
  return type(text) ~= "string" or (Readable(text) and text == "")
end

local function Empty(left, right)
  return Blank(left:GetText())
    and Blank(right and right:IsShown() and right:GetText())
end

-- Line state as plain values, so lines can be rotated without reading a half-written one
local function Grab(left, right)
  local s = { font = left:GetFontObject(), text = left:GetText(),
    color = { left:GetTextColor() } }
  if left.CanWordWrap then s.wrap = left:CanWordWrap() end
  if right and right:IsShown() then
    s.rfont, s.rtext = right:GetFontObject(), right:GetText()
    s.rcolor = { right:GetTextColor() }
  end
  return s
end

local function Put(left, right, s)
  left:SetFontObject(s.font)
  left:SetText(s.text)
  left:SetTextColor(unpack(s.color))
  if left.SetWordWrap and s.wrap ~= nil then left:SetWordWrap(s.wrap) end
  if not right then return end
  if s.rtext then
    right:SetFontObject(s.rfont)
    right:SetText(s.rtext)
    right:SetTextColor(unpack(s.rcolor))
    right:Show()
  else
    right:SetText(nil)
    right:Hide()
  end
end

-- Emptied lines may still take a line's height, so the lines below move up over them
local function Compact(line, n)
  for i = 1, n do
    local left, right = line(i)
    if not Readable(left:GetText() or "")
      or (right and not Readable(right:GetText() or "")) then
      return
    end
  end
  local to, moved = 1, false
  for from = 1, n do
    local fl, fr = line(from)
    if not Empty(fl, fr) then
      if from ~= to then
        local tl, tr = line(to)
        Put(tl, tr, Grab(fl, fr))
        Hide(fl, fr)
        moved = true
      end
      to = to + 1
    end
  end
  return moved
end

-- ItemTree keeps its divider, section rules and hint by line number and redraws them there on
-- the next frame, so moving lines puts its divider on someone else's text. With it loaded no
-- line moves: emptied lines shrink in place instead (ItemTree shrinks its own gaps this way).
-- The client keeps a FontString's font through clears, so the font object goes back on clear
local INDEX_ADDONS = { "ItemTree" }
local SHRUNK = 1
local shrunk = setmetatable({}, { __mode = "k" })

local function KeepsIndexes()
  for _, name in ipairs(INDEX_ADDONS) do
    if C_AddOns.IsAddOnLoaded(name) then return true end
  end
end

local function Unshrink(fs)
  local object = shrunk[fs]
  if not object then return end
  shrunk[fs] = nil
  fs:SetFontObject(object)
  return true
end

local function Shrink(fs)
  if shrunk[fs] then return end
  local object = fs:GetFontObject()
  local font, _, flags = fs:GetFont()
  if not (object and font) then return end
  shrunk[fs] = object
  fs:SetFont(font, SHRUNK, flags)
  return true
end

local function ShrinkEmpty(line, n)
  local changed = false
  for i = 2, n do
    local left, right = line(i)
    local Set = Empty(left, right) and Shrink or Unshrink
    changed = Set(left) or changed
    if right then changed = Set(right) or changed end
  end
  return changed
end

-- the lines are already gone from NumLines when OnTooltipCleared runs
local function UnshrinkAll(tip)
  for fs in pairs(shrunk) do
    if fs:GetParent() == tip then Unshrink(fs) end
  end
end

-- Compact leaves emptied lines at the bottom. Whether the client gives them height is
-- unknown, so measure: cut exactly what they span below the last real line (0 if
-- collapsed).
-- Every Show re-sizes the tooltip, so this reruns on each one
local function Trim(tip, line, n)
  local last = n
  while last > 1 and Empty(line(last)) do last = last - 1 end
  if last == n then return end
  local real, bottom = line(last):GetBottom(), line(n):GetBottom()
  if type(real) ~= "number" or type(bottom) ~= "number" then return end
  if canaccessvalue and not (canaccessvalue(real) and canaccessvalue(bottom)) then
    return
  end
  local cut = real - bottom
  if cut > 0.5 then tip:SetHeight(tip:GetHeight() - cut) end
end

local function SetRight(right, text, color)
  right:SetText(text)
  right:SetTextColor(color.r, color.g, color.b)
  right:Show()
end

local function RightFree(right)
  return right
    and not (right:IsShown() and Readable(right:GetText()) and right:GetText() ~= "")
end

-- Each fold's verdict goes on the right of one line; later folds in the same pass join it,
-- so Pawn, ForeverGear and GearQuest read as one line, a grey bar between them
local placed
local UpgradeTarget
local JOIN = "  |cff808080|||r  "
local WHITE_TEXT = "|cffffffff%s|r"

local function Place(tip, line, before, text)
  local target = placed or UpgradeTarget(tip, line, before)
  if not target then return false end
  if target == placed then
    target:SetText(target:GetText() .. JOIN .. text)
  else
    SetRight(target, text, HIGHLIGHT_FONT_COLOR)
  end
  placed = target
  return true
end

------------------------------------------------------------------------------ Pawn
-- PawnForever adds `|cff33ff99<scale>|r` | `<score>  |cff40ff40<gain>[ with <partner>]|r`
local PAWN_LEFT = "^|cff33ff99(.-)|r$"

-- The DPS and armour lines as the client words them: Blizzard's templates with the number
-- (12.5, 12,5) in place of %s. Stat names can be non-ASCII, so stat lines are "+N " alone.
local function TemplatePattern(template)
  local escaped = template:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
  return "^" .. escaped:gsub("%%%%[%d%$]*s", "[%%d%%.,]+") .. "$"
end
local DPS_LINE = TemplatePattern(DPS_TEMPLATE or "(%s damage per second)")
local ARMOR_LINE = TemplatePattern(ARMOR_TEMPLATE or "%s Armor")
local STAT_LINE = "^[%+%-]%d+%s"

-- texts ShortStat wrote (green, and they read like stats)
local shortened = {}
local function Shortened(left)
  if not db.short or not shortened[left:GetText()] then return false end
  local r, g, b = left:GetTextColor()
  return Number(r) and r < 0.2 and g > 0.9 and b < 0.2
end

-- Where the upgrade goes: the weapon's DPS line, the armour line, else the last stat line,
-- else the name line
function UpgradeTarget(tip, line, before)
  local last
  for i = 2, before - 1 do
    local left, right = line(i)
    local text = left and left:GetText()
    if Readable(text) and RightFree(right) then
      if text:find(DPS_LINE) or text:find(ARMOR_LINE) then return right end
      if text:find(STAT_LINE) and not Shortened(left) then last = right end
    end
  end
  if last then return last end
  local _, right = line(1)
  return RightFree(right) and right or nil
end

local function FoldPawn(tip, line, n)
  if IsShiftKeyDown() then return end
  for i = 2, n do
    local left, right = line(i)
    local scale = Readable(left:GetText()) and left:GetText():match(PAWN_LEFT)
    local value = scale and right and Readable(right:GetText()) and right:GetText()
    if value then
      local score = value:match("^(%S+)")
      local gain = value:match("|cff40ff40(.-)|r")
      if gain then gain = gain:match("^(.-) with .+$") or gain end
      Hide(left, right)
      local verdict = WHITE_TEXT:format(score)
      if gain then
        verdict = verdict .. " " .. GREEN_FONT_COLOR:WrapTextInColorCode(gain)
      end
      Place(tip, line, i, verdict)
      return true
    end
  end
end

------------------------------------------------------------------------------ ForeverGear
-- `|cff66ccffUpgrade score <n>|r` then ` <colour>(<+-d> vs equipped)|r`, ` (equipped)`,
-- ` |cffff4444(you can't use it)|r` or a grey tie. An item you can't use gets no place.
local FG_LEFT = "^|cff66ccffUpgrade score ([^|]+)|r ?(.*)$"
local FG_GAIN = { ["33ff33"] = GREEN_FONT_COLOR, ["ff4444"] = RED_FONT_COLOR }

local function FoldFG(tip, line, n)
  if IsShiftKeyDown() then return end
  for i = 2, n do
    local left, right = line(i)
    local text = left:GetText()
    local score, trail
    if Readable(text) then score, trail = text:match(FG_LEFT) end
    if score then
      if not trail:find("can't use", 1, true) then
        local hex, d = trail:match("^|cff(%x+)%(([%+%-][%d%.]+) vs equipped%)|r$")
        local color = hex and FG_GAIN[hex:lower()]
        local verdict = WHITE_TEXT:format(score)
        if color then
          verdict = verdict .. " " .. color:WrapTextInColorCode((d:gsub("%.0$", "")))
        end
        if not Place(tip, line, i, verdict) then return end
      end
      Hide(left, right)
      return true
    end
  end
end

------------------------------------------------------------------------------ GearQuest
-- A blank line, maybe its enchant lines, `|cffffd100Rank #<n> for your level[ <pair>]|r`
-- then `  |cffffffff<index>|r[  <arrow> |cff00ff00+<d>|r]`, maybe a set note, then other
-- specs' ranks; the note and ranks are `|cffd9bf73...|r` lines
local GQ_LEFT = "^|cffffd100Rank #(%d+) for your level.-|r(.*)$"
local GQ_AFTER = "^|cffd9bf73.*|r$"

local function FoldGQ(tip, line, n)
  if IsShiftKeyDown() then return end
  for i = 2, n do
    local left, right = line(i)
    local text = left:GetText()
    local rank, trail
    if Readable(text) then rank, trail = text:match(GQ_LEFT) end
    if rank then
      local up, down = trail:match("|cff00ff00(%+%d+)|r"), trail:match("|cffff4040(%-%d+)|r")
      local index = trail:match("|cffffffff([%d%.]+)|r")
      local verdict = "|cffffd100#" .. rank .. "|r"
      if index then verdict = verdict .. " " .. WHITE_TEXT:format(index) end
      if up then verdict = verdict .. " " .. GREEN_FONT_COLOR:WrapTextInColorCode(up) end
      if down then verdict = verdict .. " " .. RED_FONT_COLOR:WrapTextInColorCode(down) end
      if not Place(tip, line, i, verdict) then return end
      Hide(left, right)
      local above = line(i - 1):GetText()
      if Readable(above) and above == " " then Hide(line(i - 1)) end
      for j = i + 1, n do
        local l, r = line(j)
        local t = l:GetText()
        if not (Readable(t) and t:find(GQ_AFTER)) then break end
        Hide(l, r)
      end
      return true
    end
  end
end

------------------------------------------------------------------------------ RestedXP
-- RXP: "Item used in guide:\n<icon><guide>" then "<icon><guide>" per further step, with
-- repeats when one guide has two turn-in steps for the item
local RXP_PREFIX = "Item used in guide:\n"
local RXP_ICON = "|TInterface/GossipFrame/ActiveQuestIcon:0|t"
local RXP_LEAD = "Used in guide: "
-- guides join a row up to this many characters, so many guides don't widen the tooltip
local RXP_ROW = 46

local function FoldRXP(tip, line, n)
  if IsShiftKeyDown() then return end
  for i = 2, n do
    local first = line(i)
    local text = first:GetText()
    if Readable(text) and text:sub(1, #RXP_PREFIX) == RXP_PREFIX then
      local rows = { i }
      for j = i + 1, n do
        local t = line(j):GetText()
        if not (Readable(t) and t:sub(1, #RXP_ICON) == RXP_ICON) then break end
        rows[#rows + 1] = j
      end
      if db.rxphide then
        for _, j in ipairs(rows) do Hide(line(j)) end
        return true
      end
      local out, seen = { RXP_LEAD }, {}
      for _, j in ipairs(rows) do
        local guide = line(j):GetText():gsub("^" .. RXP_PREFIX:gsub("\n", "%%c"), "")
          :gsub("^|T.-|t", "")
        if not seen[guide] then
          seen[guide] = true
          local row = out[#out]
          if row == RXP_LEAD then
            out[#out] = row .. guide
          elseif #row + 2 + #guide <= RXP_ROW then
            out[#out] = row .. ", " .. guide
          else
            out[#out] = row .. ","
            out[#out + 1] = guide
          end
        end
      end
      for _, j in ipairs(rows) do Hide(line(j)) end
      for k, row in ipairs(out) do
        if row ~= RXP_LEAD then
          line(rows[k]):SetText((k == 1 and RXP_ICON .. " " or "") .. row)
        end
      end
      return true
    end
  end
end

------------------------------------------------------------------------------ Meionomics
-- The Best line belongs right under Sell Price, but other addons' lines can land between
-- them when their hooks run before Meionomics'
local SELL_PREFIX = SELL_PRICE .. ":"

local function Plain(text)
  return Readable(text) and text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

-- Meionomics records the verdict rows (T.bestLine..T.bestLast); they carry no fixed text to
-- match since the compact view went icon-only. Without bestLast, moving bestLine alone
-- would split an icon line from its price line, so leave it
local function FindBest(tip, line, n)
  local T = Meionomics and Meionomics.Tooltip
  local first = T and T.bestLine and T.bestLine[tip]
  local last = T and T.bestLast and T.bestLast[tip]
  if not (first and last) or first < 2 or last < first or last > n then return end
  local text = Plain(line(first):GetText())
  if not text or text == "" then return end
  return first, last
end

-- tooltips re-Show without clearing; once moved, bestLine no longer points at the verdict
local folded = setmetatable({}, { __mode = "k" })

local function FoldBest(tip, line, n)
  if folded[tip] then return end
  local first, last = FindBest(tip, line, n)
  if not first then return end
  folded[tip] = true
  local slot
  for i = 2, first - 1 do
    local text = Plain(line(i):GetText() or "")
    if not text then return end
    if text:sub(1, #SELL_PREFIX) == SELL_PREFIX then slot = i + 1 end
  end
  if not slot or slot == first then return end
  -- ItemTree's block starts with its blank gap line; rows moved past it move its divider
  if KeepsIndexes() then
    local it = rawget(_G, "ItemTree")
    local keep = type(it) == "table" and it.Keep
    local gap = type(keep) == "table" and type(keep.GAP_TEXT) == "string" and keep.GAP_TEXT
      or " "
    for i = slot, first - 1 do
      local text = line(i):GetText()
      if Readable(text) and (text == gap or text:match("^ +$")) then return end
    end
  end
  local k = last - first + 1
  local states = {}
  for i = slot, last do states[i] = Grab(line(i)) end
  for i = slot, last do
    local left, right = line(i)
    local from = i < slot + k and first + (i - slot) or i - k
    Put(left, right, states[from])
  end
  return true
end

------------------------------------------------------------------------------ Leveling BiS
-- Forever Leveling BiS's verdict as lines of the game's tooltip, in place of its block
-- (patch 64: API.GetVerdicts, API.blockOff). Plain: one line, the main spec's standing in
-- My gear's tier colours (item quality colours), its gain or loss on the right.
-- Shift: each spec's gain and score, and what it replaces. Its own window keeps its block.
-- Where MeioSim answers (warlocks), its own line replaces this one.
local BIS_ICON = "|TInterface\\AddOns\\ForeverLevelingBiS\\Media\\Icon:0|t "
local BIS_UPGRADE = 0.05 -- FLBiS's UPGRADE: the least gain it calls one
local BIS, EPIC, RARE, POOR = { 255, 128, 0 }, { 163, 53, 238 }, { 0, 112, 221 }, { 157, 157, 157 }
local WHITE, GREEN, RED = { 255, 255, 255 }, { 25, 255, 25 }, { 255, 32, 32 }

local function C(c, text)
  return ("|cff%02x%02x%02x%s|r"):format(c[1], c[2], c[3], text)
end

local function Tier(ratio)
  return (ratio >= 0.97 and BIS) or (ratio > 0.85 and EPIC) or (ratio > 0.5 and RARE) or POOR
end

local function Standing(v)
  if v.unlock then
    if v.laterBest then return C(BIS, ("Best in slot at %d"):format(v.unlock)) end
    if not v.laterRatio then return nil end
    return C(Tier(v.laterRatio), ("%d%% of best at %d, #%d %s"):format(
      math.floor(v.laterRatio * 100), v.unlock, v.laterRank, v.laterLabel))
  end
  if v.best then return C(BIS, "Best in slot") end
  if not v.ratio then return nil end
  local text = ("%d%% of best"):format(math.floor(v.ratio * 100))
  if v.rank then text = text .. (", #%d %s"):format(v.rank, v.slotLabel) end
  return C(Tier(v.ratio), text)
end

-- "+8% upgrade" (the share of what it replaces), "+6.1" without one; `all` adds losses
local function Gain(v, all)
  if v.loading or not v.delta then return nil end
  if v.empty then return C(GREEN, "fills empty slot") end
  local d = v.delta
  local pct = v.base and v.base > 0 and d / v.base * 100
  local num = ("%+.1f"):format(d)
  if pct and math.abs(pct) >= 1 and math.abs(pct) < 1000 then
    num = ("%+d%%"):format(pct < 0 and math.ceil(pct - 0.5) or math.floor(pct + 0.5))
  end
  if d >= BIS_UPGRADE then return C(GREEN, num .. " upgrade") end
  if not all then return nil end
  if d <= -BIS_UPGRADE then return C(RED, num .. " downgrade") end
  return C(WHITE, "no change")
end

local function Score(v)
  return C(WHITE, ("%.1f"):format(v.score or 0))
end

local function SpecRight(v)
  if v.reason then return C(RED, v.reason) end
  local lead
  if v.unlock then
    lead = C(RED, ("level %d"):format(v.unlock))
  elseif v.worn then
    lead = C(WHITE, v.have)
  else
    lead = Gain(v, true)
  end
  return lead and (lead .. "  " .. Score(v)) or Score(v)
end

local function OwnWindow(frame)
  while frame do
    if frame.addsBlock then return true end
    local name = frame.GetName and frame:GetName()
    if type(name) == "string" and name:find("^ForeverLevelingBiS") then return true end
    frame = frame.GetParent and frame:GetParent()
  end
end

local function DisplayedLink(tip)
  local link
  if TooltipUtil and TooltipUtil.GetDisplayedItem then
    link = select(2, TooltipUtil.GetDisplayedItem(tip))
  end
  if not Readable(link) and tip.GetItem then link = select(2, tip:GetItem()) end
  return Readable(link) and link or nil
end

local function AddBis(tip)
  local api = ForeverLevelingBiS_API
  if not (db.bis and api and api.GetVerdicts) then return end
  if tip ~= GameTooltip and tip ~= ItemRefTooltip then return end
  if tip:IsForbidden() or OwnWindow(tip:GetOwner()) then return end
  local link = DisplayedLink(tip)
  if not link then return end
  -- MeioSim's Sim DPS line (rank on Shift) is the verdict where it answers; FLBiS's line
  -- stays for other classes and without MeioSim. FLBiS's own block stays off either way
  local sim = MeioSim and MeioSim.API
  if sim and sim.ShowsTooltip and sim.ShowsTooltip(link) then return end
  local held = api.ShowsWorn and api.ShowsWorn(tip, link)
  local main, offs = api.GetVerdicts(link, held)
  if not main or main.cant then return end
  local shift = IsShiftKeyDown()
  local standing = not main.reason and Standing(main)
  -- losses show without Shift too: a loot roll needs no for an answer as much as yes
  local gain = not main.reason and not main.worn and Gain(main, true)
  local verdict = not main.reason and main.score and Score(main)
  if gain then verdict = verdict and (verdict .. "  " .. gain) or gain end
  if standing or verdict or shift then
    local left = BIS_ICON .. (standing or C(WHITE, "Leveling BiS"))
    if verdict then tip:AddDoubleLine(left, verdict) else tip:AddLine(left) end
  end
  if not shift then
    -- one hint per tooltip across our addons (meioShiftHint, cleared with the tooltip)
    if (standing or verdict) and not tip.meioShiftHint then
      tip.meioShiftHint = true
      tip:AddLine("|cff999999Shift: more|r")
    end
    return
  end
  -- the main spec's line: "<spec>: replaces <worn>" | "<score> vs <worn's score>"
  local what, score = nil, Score(main)
  if main.reason then
    what, score = C(RED, main.reason), nil
  elseif main.worn then
    what = main.have
  elseif main.empty then
    what = "empty slot"
  elseif main.bothHands then
    what = "replaces both hands"
  elseif main.vs then
    what = "replaces " .. main.vs
  end
  if what and score and main.base and not main.worn then
    score = score .. C(WHITE, (" vs %.1f"):format(main.base))
  end
  local spec = main.label or "Score"
  local left = what and ("%s: %s"):format(spec, what) or spec
  if score then
    tip:AddDoubleLine(left, score, 1, 1, 1)
  else
    tip:AddLine(left, 1, 1, 1)
  end
  for _, o in ipairs(offs) do tip:AddDoubleLine(o.label, SpecRight(o), 1, 1, 1) end
end

local function SafeBis(tip)
  local ok, err = pcall(AddBis, tip)
  if not ok then geterrorhandler()(err) end
end

local function BlockOff()
  local api = ForeverLevelingBiS_API
  if api and api.GetVerdicts then api.blockOff = db.bis end
end

------------------------------------------------------------------------------ Blizzard's lines
-- The game's own item lines, read by the client's format strings so every language matches.
-- Equip stat lines take the game's short stat names (ITEM_MOD_*_SHORT): "Equip: Increases
-- damage and healing done by magical spells and effects by up to 12." reads "+12 Spell Power"
local MAGIC = "[%^%$%(%)%%%.%[%]%*%+%-%?]"

-- a format string as a whole-line pattern, each %d / %1$d / %.1f / %s a capture
local function FormatPattern(format)
  local marked = format:gsub("%%%%", "\2"):gsub("%%%d?%$?[%-%d%.]*[dfs]", "\1")
  return "^" .. marked:gsub(MAGIC, "%%%0"):gsub("\1", "(.-)"):gsub("\2", "%%%%") .. "$"
end

-- TOOLTIP_ITEM_STAT_<key>_INCREASE whose ITEM_MOD_ short name isn't <key>, <key>_DONE or
-- <key>_RATING
local STAT_ALIAS = { CRIT_PERCENT = "CRIT_RATING", HIT_PERCENT = "HIT_RATING",
  HASTE_PCT = "HASTE_RATING", DODGE_PCT = "DODGE_RATING", PARRY_PCT = "PARRY_RATING",
  EXPERTISE_PCT = "EXPERTISE_RATING", BLOCK_CHANCE = "BLOCK_RATING",
  DEFENSE = "DEFENSE_SKILL_RATING", MANA_REGEN = "POWER_REGEN0", DUAL_WIELDING = "DUAL_WIELD",
  THROWN_WEAPONS = "THROWN" }

local function ShortName(key)
  key = STAT_ALIAS[key] or key:gsub("^SD_VS_", "SPELL_DAMAGE_VS_")
    :gsub("^AP_VS_", "ATTACK_POWER_VS_"):gsub("^SKILL_", ""):gsub("TWO%-HANDED_", "TWOHANDED_")
  for _, k in ipairs({ key, key .. "_DONE", key .. "_RATING" }) do
    local name = _G["ITEM_MOD_" .. k .. "_SHORT"]
    -- "Mana Per 5 Sec." loses its full stop
    if type(name) == "string" and name ~= "" then return (name:gsub("%.$", "")) end
  end
end

-- rules: { pattern, sign, name, "%" or "" }; two (healing and damage in one line): { pattern,
-- healing sign, damage sign, damage first }. Built on the first item tooltip: walks _G once
local rules, two, setPrefixes
local function BuildRules()
  rules, two, setPrefixes = {}, {}, {}
  local equip = type(ITEM_SPELL_TRIGGER_ONEQUIP) == "string" and ITEM_SPELL_TRIGGER_ONEQUIP
  if not equip then return end
  local function Add(list, format, rule)
    if format:sub(1, #equip) ~= equip then return end
    -- set bonuses carry the same words without "Equip: "
    for _, f in ipairs({ format, strtrim(format:sub(#equip + 1)) }) do
      list[#list + 1] = { FormatPattern(f), unpack(rule) }
    end
  end
  local heal, damage = ITEM_MOD_SPELL_HEALING_DONE_SHORT, ITEM_MOD_SPELL_DAMAGE_DONE_SHORT
  for name, format in pairs(_G) do
    if type(name) == "string" and type(format) == "string"
      and name:sub(1, 18) == "TOOLTIP_ITEM_STAT_" then
      local key, way = name:match("^TOOLTIP_ITEM_STAT_(.+)_([A-Z]+CREASE)$")
      local h, d = name:match("^TOOLTIP_ITEM_STAT_SPELL_HEALING_([A-Z]+CREASE)_DAMAGE_([A-Z]+CREASE)$")
      local _, figures = format:gsub("%%%d?%$?[%-%d%.]*[dfs]", "")
      if h and figures == 2 and heal and damage then
        Add(two, format, { h == "INCREASE" and "+" or "-", d == "INCREASE" and "+" or "-",
          format:match("%%(%d)%$") == "2" })
      elseif key and not h and figures == 1 then
        local short = ShortName(key)
        if short then
          Add(rules, format, { way == "INCREASE" and "+" or "-", short,
            format:find("%%%%") and "%" or "" })
        end
      end
    end
  end
  for _, format in ipairs({ ITEM_SET_BONUS, ITEM_SET_BONUS_GRAY }) do
    local prefix = type(format) == "string" and format:match("^(.-)%%s$")
    if prefix and prefix ~= "" then
      setPrefixes[#setPrefixes + 1] = "^(" .. prefix:gsub(MAGIC, "%%%0"):gsub("%%%%d", "%%d+")
        .. ")(.+)$"
    end
  end
end

-- "1.0" reads "1" (a single zero only, so "1,000" stays)
local function Figure(n)
  return (n:gsub("^(%d+)[%.,]0$", "%1"))
end

local function ShortStat(text)
  for _, r in ipairs(rules) do
    local n = text:match(r[1])
    if n and n:find("^[%d%.,]+$") then return r[2] .. Figure(n) .. r[4] .. " " .. r[3] end
  end
  for _, r in ipairs(two) do
    local a, b = text:match(r[1])
    if a then
      if r[4] then a, b = b, a end
      return ("%s%s %s, %s%s %s"):format(r[2], a, ITEM_MOD_SPELL_HEALING_DONE_SHORT, r[3], b,
        ITEM_MOD_SPELL_DAMAGE_DONE_SHORT)
    end
  end
end

-- English only: "30 sec" reads "30s", "(2 Min Cooldown)" "(2 min cooldown)" and "1.0%" "1%"
-- on Use, Equip, Chance on hit and Set lines
local ENGLISH = GetLocale():sub(1, 2) == "en"
local SPELL_LINE = { "^Use: ", "^Equip: ", "^Chance on hit: ", "^Set: ", "^%(%d+%) Set: " }

local function Tidy(text)
  local spell
  for _, p in ipairs(SPELL_LINE) do spell = spell or text:find(p) end
  if not spell then return end
  local out = text:gsub("%((%d+) Min Cooldown%)", "(%1 min cooldown)")
    :gsub("%((%d+) Sec Cooldown%)", "(%1s cooldown)")
    :gsub("(%d) sec%f[%A]", "%1s"):gsub("(%d+)%.0%%", "%1%%")
  if out ~= text then return out end
end

local memo, memoSize = {}, 0
local function Shorten(text)
  local done = memo[text]
  if done ~= nil then return done end
  local short = ShortStat(text)
  if not short then
    for _, p in ipairs(setPrefixes) do
      local prefix, rest = text:match(p)
      local s = rest and ShortStat(rest)
      if s then
        short = prefix .. s
        break
      end
    end
  end
  if short then shortened[short] = true end
  if not short and ENGLISH then short = Tidy(text) end
  -- bag and character tooltips refresh several times a second; the cache stays bounded
  if memoSize > 500 then
    wipe(memo)
    memoSize = 0
  end
  memo[text], memoSize = short or false, memoSize + 1
  return short or false
end

local Hidden
local function ShortenLines(tip, line, n)
  if IsShiftKeyDown() or not DisplayedLink(tip) then return end
  if not rules then BuildRules() end
  local changed
  for i = 2, n do
    local left = line(i)
    local text = left:GetText()
    -- a line you hide goes by the game's wording
    if Readable(text) and text ~= "" and not Hidden(text) then
      local short = Shorten(text)
      if short then
        left:SetText(short)
        changed = true
      end
    end
  end
  return changed
end

local function Patterns(...)
  local list = {}
  for i = 1, select("#", ...) do
    local format = select(i, ...)
    if type(format) == "string" then list[#list + 1] = FormatPattern(format) end
  end
  return list
end
local REQUIRES, BOUND, DURABILITY

-- the game draws a requirement white when you meet it and red when you don't
local function White(color)
  if type(color) ~= "table" then return false end
  local r, g, b = color.r, color.g, color.b
  return Number(r) and r > 0.99 and g > 0.99 and b > 0.99
end

local function Matches(list, text)
  for _, p in ipairs(list) do
    if text:find(p) then return true end
  end
end

-- Dropped before the game draws them (a line pre-call returning true), so nothing moves and
-- no gap is left: a line moved up into one added without wrap would stretch the tooltip.
-- Only the tooltips players see: addons reading their own hidden tooltip still get every line
local VISIBLE = {}

local function ItemTooltip(tip)
  local info = tip.GetProcessingTooltipInfo and tip:GetProcessingTooltipInfo()
  local data = info and info.tooltipData
  return data and data.type == Enum.TooltipDataType.Item
end

local function Drop(tip, data)
  if not (VISIBLE[tip] and data) or IsShiftKeyDown() or not ItemTooltip(tip) then
    return false
  end
  local text = data.leftText
  if not (Readable(text) and text ~= "") then return false end
  if Readable(data.rightText) and data.rightText ~= "" then return false end
  if not REQUIRES then
    REQUIRES = Patterns(ITEM_MIN_LEVEL, ITEM_CLASSES_ALLOWED, ITEM_RACES_ALLOWED, ITEM_MIN_SKILL,
      ITEM_REQ_SKILL, ITEM_REQ_REPUTATION, ITEM_REQ_ALLIANCE, ITEM_REQ_HORDE)
    BOUND = Patterns(ITEM_SOULBOUND, ITEM_UNIQUE, ITEM_UNIQUE_MULTIPLE)
    DURABILITY = Patterns(DURABILITY_TEMPLATE)[1]
  end
  if db.bound and Matches(BOUND, text) then return true end
  if db.durability and DURABILITY then
    local now, max = text:match(DURABILITY)
    if now and now == max then return true end
  end
  -- a coloured part (an unmet class in a list) keeps the line
  return db.reqs and White(data.leftColor) and not text:find("|c", 1, true)
    and Matches(REQUIRES, text) or false
end

local function SafeDrop(tip, data)
  local ok, drop = pcall(Drop, tip, data)
  if not ok then
    geterrorhandler()(drop)
    return false
  end
  return drop
end

------------------------------------------------------------------------------ hidden lines
-- db.hide: lower-case texts; a line whose plain text (no colours, icons) contains one hides
local function Bare(text)
  if not Readable(text) then return nil end
  local plain = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    :gsub("|A.-|a", ""):gsub("\n", " ")
  return strtrim(plain)
end

function Hidden(text)
  local plain = Bare(text)
  if not plain or plain == "" then return false end
  plain = plain:lower()
  for _, h in ipairs(db.hide) do
    if plain:find(h, 1, true) then return true end
  end
  return false
end

local function HideChosen(tip, line, n)
  if not db.hide or #db.hide == 0 or IsShiftKeyDown() then return end
  local changed
  for i = 2, n do
    local left, right = line(i)
    if Hidden(left:GetText()) or (right and right:IsShown() and Hidden(right:GetText())) then
      Hide(left, right)
      changed = true
    end
  end
  return changed
end

------------------------------------------------------------------------------ wiring
-- Forever may omit item level entirely. Shift restores hidden requirements, but
-- the level needed to equip an item is a different number from its item level.
local levelFormat = ITEM_LEVEL or "Item Level %d"
local levelPattern = FormatPattern(levelFormat)
local function AddLevel(tip, data)
  if not db.level or not VISIBLE[tip] or tip:IsForbidden() then return end
  local link = DisplayedLink(tip)
  if not link then return end
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(link)
  if not Number(class) or (class ~= Enum.ItemClass.Weapon and class ~= Enum.ItemClass.Armor) then
    return
  end
  local kind = Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemLevel
  if kind and data and data.lines then
    for _, line in ipairs(data.lines) do
      if Number(line.type) and line.type == kind then return end
    end
  end
  -- FlareUI and other tooltip addons append their lines outside data.lines.
  local line = Lines(tip)
  for i = 2, tip:NumLines() do
    local left = line(i)
    local text = left and Bare(left:GetText())
    if text and text:find(levelPattern) then return end
  end
  local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
  if not ok or not Number(level) or level <= 0 then level = select(4, C_Item.GetItemInfo(link)) end
  if not Number(level) or level <= 0 then return end
  local c = NORMAL_FONT_COLOR
  tip:AddLine(levelFormat:format(level), c.r, c.g, c.b)
end

local function SafeLevel(tip, data)
  local ok, err = pcall(AddLevel, tip, data)
  if not ok then geterrorhandler()(err) end
end

local busy = false
local emptied = setmetatable({}, { __mode = "k" })
local function Fold(tip)
  if busy or tip:IsForbidden() then return end
  local n = tip:NumLines()
  if n < 2 then return end
  local line = Lines(tip)
  placed = nil
  local changed = db.short and ShortenLines(tip, line, n)
  changed = db.meio and FoldBest(tip, line, n) or changed
  changed = db.pawn and FoldPawn(tip, line, n) or changed
  changed = db.fg and FoldFG(tip, line, n) or changed
  changed = db.gq and FoldGQ(tip, line, n) or changed
  changed = (db.rxp or db.rxphide) and FoldRXP(tip, line, n) or changed
  changed = HideChosen(tip, line, n) or changed
  if changed then emptied[tip] = true end
  local moved
  if not emptied[tip] then
    moved = false
  elseif KeepsIndexes() then
    moved = ShrinkEmpty(line, n)
  else
    -- lines added on a later Show (Meionomics' Shift ledger) land below the emptied ones
    moved = Compact(line, n)
  end
  if changed or moved then
    busy = true
    tip:Show()
    busy = false
  end
  Trim(tip, line, n)
end

local function Safe(tip)
  local ok, err = pcall(Fold, tip)
  if not ok then
    busy = false
    geterrorhandler()(err)
  end
end

-- runs on every line of every tooltip and can't be taken off again: only once a hide is on
local dropping
local function StartDrop()
  if dropping or not (db.bound or db.durability or db.reqs) then return end
  if not (TooltipDataProcessor and TooltipDataProcessor.AddLinePreCall) then return end
  dropping = true
  -- by line type, and Soulbound has its own (ItemBinding)
  TooltipDataProcessor.AddLinePreCall(TooltipDataProcessor.AllTypes, SafeDrop)
end

-- after any setting changed
local function Apply()
  BlockOff()
  StartDrop()
end

local function Install()
  for _, name in ipairs(TOOLTIPS) do
    local tip = _G[name]
    if tip then
      VISIBLE[tip] = true
      hooksecurefunc(tip, "Show", Safe)
      pcall(tip.HookScript, tip, "OnTooltipCleared", function()
        folded[tip], emptied[tip], tip.meioShiftHint = nil, nil, nil
        UnshrinkAll(tip)
      end)
    end
  end
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, SafeLevel)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, SafeBis)
  end
  Apply()
end
------------------------------------------------------------------------------ settings
-- Chat toggles and the Settings panel (Esc > Options > AddOns > MeioTooltips) share these
-- words and both write MeioTooltipsDB
local FOLDS = {
  { key = "pawn", label = "Pawn on stat line",
    tip = "Pawn's score and upgrade % go on the right of the damage, armour or last stat line"
      .. " and its scale line hides (Shift shows it). Off: Pawn's lines as Pawn adds them." },
  { key = "fg", label = "ForeverGear gain",
    tip = "ForeverGear's score and gain over what you wear join the right of the damage, armour"
      .. " or last stat line; its line hides (Shift shows it). Off: ForeverGear's own line." },
  { key = "gq", label = "GearQuest rank",
    tip = "GearQuest's rank for your level, score and gain (\"#3 72 +12\") join the right of the"
      .. " damage, armour or last stat line; its line, the gap above it and the other specs'"
      .. " ranks hide (Shift shows them). Off: GearQuest's own lines." },
  { key = "rxp", label = "RestedXP merged",
    tip = "RestedXP's \"Item used in guide\" lines merge into one (two when there are many),"
      .. " every guide named once (Shift shows RestedXP's own lines). Off: their own lines." },
  { key = "rxphide", label = "RestedXP hidden",
    tip = "RestedXP's \"Item used in guide\" lines hide; hold Shift to see them. Off: they show"
      .. " (merged into one when RestedXP merged is on)." },
  { key = "meio", label = "Meionomics up",
    tip = "Meionomics' price lines move up to just under Sell Price when another addon's lines"
      .. " landed between them. Off: they stay where they were added." },
  { key = "bis", label = "BiS as one line",
    tip = "Forever Leveling BiS's verdict as one plain line (standing, score, and the upgrade"
      .. " or downgrade) in place of its boxed block. Shift adds each spec's score and what it"
      .. " replaces. Off: its own block." },
}

-- the game's own lines; Shift shows them as the game wrote them
local TRIMS = {
  { key = "level", label = "Show item level",
    tip = "Show item level on weapons and armour, including when you hold Shift." },
  { key = "short", label = "Short Equip lines",
    tip = "\"Equip: Increases damage and healing done by magical spells and effects by up to 12.\""
      .. " reads \"+12 Spell Power\", set bonuses too; on Use lines \"30 sec\" reads \"30s\"."
      .. " Shift shows the game's wording." },
  { key = "bound", label = "Hide Soulbound",
    tip = "The Soulbound and Unique lines hide (Binds when picked up or equipped and"
      .. " Unique-Equipped stay). Shift shows them." },
  { key = "durability", label = "Hide durability",
    tip = "Durability hides while the item is undamaged and comes back once it needs repair."
      .. " Shift shows it." },
  { key = "reqs", label = "Hide met reqs",
    tip = "Level, class, race, skill and reputation requirements you already meet hide; the ones"
      .. " you don't stay, in red. Shift shows them." },
}

local ALL = {}
for _, list in ipairs({ FOLDS, TRIMS }) do
  for _, f in ipairs(list) do ALL[#ALL + 1] = f end
end

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffb090ffMeioTooltips:|r " .. msg)
end

local function OnOff(on)
  return on and "|cff80ff80on|r" or "|cffff8080off|r"
end

local function Cmd(text)
  return "|cffffd100" .. text .. "|r"
end

local function Help()
  Print("folds other addons' tooltip lines into Blizzard's own and trims Blizzard's. Hold Shift"
    .. " for the detail.")
  local add = DEFAULT_CHAT_FRAME
  for _, f in ipairs(ALL) do
    add:AddMessage(("  %s - %s (now %s)"):format(Cmd("/meiotooltips " .. f.key .. " on||off"),
      f.label, OnOff(db[f.key])))
  end
  add:AddMessage(("  %s - hide lines containing a text; alone, over an item: its lines to"
    .. " pick from; %s shows one again; Shift shows them all"):format(
    Cmd("/meiotooltips hide <text||n>"), Cmd("/meiotooltips unhide <n>")))
  add:AddMessage(("  %s - default settings, nothing hidden"):format(Cmd("/meiotooltips reset")))
  add:AddMessage(("  Settings: Esc > Options > AddOns > MeioTooltips (%s)")
    :format(Cmd("/meiotooltips settings")))
end

-- the hovered tooltip's lines from the last /meiotooltips hide, for /meiotooltips hide <n>
local listed = {}

local function ListTooltip()
  if not GameTooltip:IsShown() or GameTooltip:IsForbidden() then return false end
  local line = Lines(GameTooltip)
  wipe(listed)
  for i = 2, GameTooltip:NumLines() do
    local text = Bare(line(i):GetText())
    if text and text ~= "" then listed[#listed + 1] = text end
  end
  if #listed == 0 then return false end
  Print(("this tooltip's lines (%s hides one):"):format(Cmd("/meiotooltips hide <n>")))
  for i, text in ipairs(listed) do DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s"):format(i, text)) end
  return true
end

local function ListHidden()
  if #db.hide == 0 then
    Print(("nothing hidden. Hover an item and type %s to pick a line."):format(
      Cmd("/meiotooltips hide")))
    return
  end
  Print("hiding lines that contain (Shift shows them):")
  for i, text in ipairs(db.hide) do DEFAULT_CHAT_FRAME:AddMessage(("  %d. %s"):format(i, text)) end
  DEFAULT_CHAT_FRAME:AddMessage(("  %s shows one again, %s all"):format(
    Cmd("/meiotooltips unhide <n>"), Cmd("/meiotooltips unhide all")))
end

local function HideText(arg)
  if arg == "" then
    if not ListTooltip() then ListHidden() end
    return
  end
  local text = strtrim((tonumber(arg) and listed[tonumber(arg)] or arg):lower())
  if tContains(db.hide, text) then
    Print(("already hiding \"%s\""):format(text))
    return
  end
  table.insert(db.hide, text)
  Print(("hiding lines that contain \"%s\" (Shift shows them; %s to undo)"):format(text,
    Cmd("/meiotooltips unhide " .. #db.hide)))
end

local function Unhide(arg)
  if arg == "all" then
    wipe(db.hide)
    Print("nothing hidden")
    return
  end
  local i = tonumber(arg)
  if not (i and db.hide[i]) then
    for j, text in ipairs(db.hide) do
      if text == arg then i = j end
    end
  end
  if i and db.hide[i] then
    Print(("showing lines with \"%s\" again"):format(table.remove(db.hide, i)))
  else
    ListHidden()
  end
end

local category

local function Register()
  if category or not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
  local layout
  category, layout = Settings.RegisterVerticalLayoutCategory("MeioTooltips")
  if layout and CreateSettingsListSectionHeaderInitializer then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Item tooltips",
      "Which addons' lines are folded into Blizzard's own. Hold Shift on a tooltip for the"
        .. " detail."))
  end
  for _, f in ipairs(FOLDS) do
    local setting = Settings.RegisterAddOnSetting(category, "MEIOTOOLTIPS_" .. f.key:upper(),
      f.key, db, Settings.VarType.Boolean, f.label, DEFAULTS[f.key])
    if f.key == "bis" then setting:SetValueChangedCallback(Apply) end
    Settings.CreateCheckbox(category, setting, f.tip)
  end
  if layout and CreateSettingsListSectionHeaderInitializer then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Blizzard's lines",
      "Shorter wording and fewer lines in the game's own item tooltips. Hold Shift for them as"
        .. " the game wrote them."))
  end
  for _, f in ipairs(TRIMS) do
    local setting = Settings.RegisterAddOnSetting(category, "MEIOTOOLTIPS_" .. f.key:upper(),
      f.key, db, Settings.VarType.Boolean, f.label, DEFAULTS[f.key])
    setting:SetValueChangedCallback(Apply)
    Settings.CreateCheckbox(category, setting, f.tip)
  end
  if layout and CreateSettingsListSectionHeaderInitializer then
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer("Hidden lines",
      "Hide any line you never read: hover an item, type /meiotooltips hide and pick its"
        .. " number, or /meiotooltips hide <text> for every line containing that text. Shift"
        .. " shows them."))
  end
  if layout and CreateSettingsButtonInitializer then
    layout:AddInitializer(CreateSettingsButtonInitializer("Hidden lines", "List in chat",
      ListHidden, "Every text hidden, with /meiotooltips unhide to show one again.", true))
  end
  Settings.RegisterAddOnCategory(category)
end

local function OpenSettings()
  if category then
    Settings.OpenToCategory(category:GetID())
  else
    Help()
  end
end
MeioTooltips_OpenSettings = OpenSettings

-- MeioTooltipFold is this addon before the rename. With its folder still loaded both would
-- fold the same lines and register the same commands, so this one stays idle and takes the old
-- settings at logout (next time, without the old folder, they are ours). Its global isn't in
-- our SavedVariables: our file loading second would overwrite the old addon's live table
local OLD = "MeioTooltipFold"
local function OldLoaded() return C_AddOns.IsAddOnLoaded(OLD) end

local BY_KEY = {}
for _, f in ipairs(ALL) do BY_KEY[f.key] = f end

SLASH_MEIOTOOLTIPS1 = "/meiotooltips"
-- the old folder, loaded first (OptionalDeps), still owns /tooltipfold
if not OldLoaded() then SLASH_MEIOTOOLTIPS2 = "/tooltipfold" end
SlashCmdList.MEIOTOOLTIPS = function(msg)
  if OldLoaded() then
    Print(("idle while the old %s addon is enabled: disable it and /reload"):format(OLD))
    return
  end
  local key, arg = strtrim(msg or ""):lower():match("^(%S*)%s*(.-)$")
  local f = BY_KEY[key]
  if key == "" or key == "settings" or key == "options" then
    OpenSettings()
  elseif key == "help" or key == "?" then
    Help()
  elseif f and (arg == "on" or arg == "off" or arg == "") then
    if arg == "" then db[key] = not db[key] else db[key] = arg == "on" end
    Apply()
    Print(("%s %s"):format(f.label, OnOff(db[key])))
  elseif key == "hide" then
    HideText(arg)
  elseif key == "unhide" then
    Unhide(arg)
  elseif key == "reset" then
    wipe(db)
    for k, v in pairs(DEFAULTS) do db[k] = v end
    db.hide = {}
    Apply()
    Print("default settings, nothing hidden")
  else
    Print(("unknown command \"%s\""):format(strtrim(msg or "")))
    Help()
  end
end

local function Load()
  MeioTooltipsDB = type(MeioTooltipsDB) == "table" and MeioTooltipsDB or {}
  db = MeioTooltipsDB
  for k, v in pairs(DEFAULTS) do
    if db[k] == nil then db[k] = v end
  end
  if type(db.hide) ~= "table" then db.hide = {} end
end

local function Login()
  if OldLoaded() then
    Print(("the old %s addon is still enabled, so MeioTooltips is idle: disable %s in the"
      .. " AddOns list and /reload (MeioTooltips replaces it and keeps its settings)")
      :format(OLD, OLD))
    return
  end
  Install()
  local ok, err = pcall(Register)
  if not ok then geterrorhandler()(err) end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_LOGOUT")
f:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" then
    if name == "MeioTooltips" then Load() end
  elseif event == "PLAYER_LOGOUT" then
    local old = rawget(_G, "MeioTooltipFoldDB")
    if OldLoaded() and type(old) == "table" then
      MeioTooltipsDB = old
    end
  else
    Login()
  end
end)
if IsLoggedIn() then
  Load()
  Login()
  f:UnregisterEvent("PLAYER_LOGIN")
end
