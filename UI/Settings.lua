-- TmogCompetition: settings window (opened from the gear icon on the main window).
local ADDON, ns = ...
local TC, S = ns.TC, ns.Style
local C = S.C

local Settings = {}
ns.Settings = Settings

local WIDTH, HEIGHT = 330, 548
local PAD = 16
local INNER = WIDTH - 2 * PAD

-- Re-translates every open window after the language changes.
function ns.ApplyLanguage(lang)
    TC.db.language = lang
    ns.SetLanguage(lang)
    S:Relocalize()
    TC:Refresh()
    if ns.Gallery then ns.Gallery:Refresh() end
    if ns.Explore then ns.Explore:Refresh() end
    Settings:Refresh()
end

function Settings:Build()
    if self.frame then return end
    local f = S:Window("TmogCompetitionSettings", WIDTH, HEIGHT, "SETTINGS_TITLE")
    self.frame = f
    f:SetFrameStrata("DIALOG")

    local langLabel = S:Label(f, "SETTINGS_LANGUAGE")
    langLabel:SetPoint("TOPLEFT", PAD, -50)

    self.langButtons = {}
    for i, lang in ipairs(ns.LANGUAGES) do
        local b = S:Button(f, lang.label, INNER, 26, "secondary", function() ns.ApplyLanguage(lang.key) end)
        b:SetPoint("TOPLEFT", PAD, -66 - (i - 1) * 30)
        b.key = lang.key
        self.langButtons[i] = b
    end

    local generalLabel = S:Label(f, "SETTINGS_GENERAL")
    generalLabel:SetPoint("TOPLEFT", PAD, -172)

    self.announce = S:Checkbox(f, "SETTINGS_ANNOUNCE",
        "SETTINGS_ANNOUNCE_TIP",
        function() return TC.db.announce end,
        function(value) TC.db.announce = value end)
    self.announce:SetPoint("TOPLEFT", PAD, -188)
    self.announce:SetWidth(INNER)

    self.autoShow = S:Checkbox(f, "SETTINGS_AUTO_SHOW",
        "SETTINGS_AUTO_SHOW_TIP",
        function() return TC.db.autoShow end,
        function(value) TC.db.autoShow = value end)
    self.autoShow:SetPoint("TOPLEFT", PAD, -214)
    self.autoShow:SetWidth(INNER)

    self.viewer = S:Checkbox(f, "SETTINGS_VIEWER",
        "SETTINGS_VIEWER_TIP",
        function() return TC.db.viewer end,
        function(value) TC:SetViewer(value) end)
    self.viewer:SetPoint("TOPLEFT", PAD, -240)
    self.viewer:SetWidth(INNER)

    -- Rules set by the leader and sent to everyone (greyed out for the others).
    local rulesLabel = S:Label(f, "SETTINGS_RULES")
    rulesLabel:SetPoint("TOPLEFT", PAD, -276)

    self.restartRounds = S:Checkbox(f, "SETTINGS_RESTART_ROUNDS",
        "SETTINGS_RESTART_ROUNDS_TIP",
        function() return TC.db.restartRounds end,
        function(value) TC.db.restartRounds = value end)
    self.restartRounds:SetPoint("TOPLEFT", PAD, -292)
    self.restartRounds:SetWidth(INNER)

    self.juryMode = S:Checkbox(f, "SETTINGS_JURY",
        "SETTINGS_JURY_TIP",
        function() return TC.db.juryMode end,
        function(value) TC:SetRule("juryMode", value) end)
    self.juryMode:SetPoint("TOPLEFT", PAD, -318)
    self.juryMode:SetWidth(INNER)

    self.viewersVote = S:Checkbox(f, "SETTINGS_VIEWERS_VOTE",
        "SETTINGS_VIEWERS_VOTE_TIP",
        function() return TC.db.viewersVote end,
        function(value) TC:SetRule("viewersVote", value) end)
    self.viewersVote:SetPoint("TOPLEFT", PAD, -344)
    self.viewersVote:SetWidth(INNER)

    -- Draw style: carousel or wheel, for the theme draw and the player draw separately.
    local styleLabel = S:Label(f, "SETTINGS_DRAW_STYLE")
    styleLabel:SetPoint("TOPLEFT", PAD, -386)
    self.styleRows = {}
    local labelW = 104
    local btnW = math.floor((INNER - labelW - 4) / 2)
    for i, row in ipairs({ { key = "themeSpinner", label = "SETTINGS_DRAW_THEMES" },
                           { key = "playerSpinner", label = "SETTINGS_DRAW_PLAYERS" } }) do
        local y = -404 - (i - 1) * 32
        local text = S:Text(f, 12, C.text)
        text:SetPoint("TOPLEFT", PAD, y)
        text:SetSize(labelW, 26)
        S:Static(text, row.label)
        row.buttons = {}
        for j, style in ipairs(ns.Reel.STYLES) do
            local b = S:Button(f, style == "wheel" and "SETTINGS_STYLE_WHEEL" or "SETTINGS_STYLE_REEL", btnW, 26,
                "secondary", function()
                    TC.db[row.key] = style
                    self:Refresh()
                    if ns.Wheel then ns.Wheel:ApplyStyle() end
                    if ns.PlayerDraw then ns.PlayerDraw:ApplyStyle() end
                    TC:Refresh()
                end, "SETTINGS_DRAW_STYLE_TIP")
            b:SetPoint("TOPLEFT", PAD + labelW + (j - 1) * (btnW + 4), y)
            b.style = style
            row.buttons[j] = b
        end
        self.styleRows[i] = row
    end

    local note = S:Text(f, 10, C.muted, "CENTER")
    note:SetPoint("BOTTOM", 0, 16)
    note:SetWidth(INNER)
    S:Static(note, "SETTINGS_SAVED_NOTE")

    f:SetScript("OnShow", function() self:Refresh() end)
end

function Settings:Refresh()
    if not self.frame or not self.frame:IsShown() or not TC.db then return end
    local current = TC.db.language or "auto"
    for _, b in ipairs(self.langButtons) do
        b:SetSelected(b.key == current)
    end
    self.announce:Update()
    self.autoShow:Update()
    self.viewer:Update()
    local isLeader = TC:IsLeader()
    for _, box in ipairs({ self.restartRounds, self.juryMode, self.viewersVote }) do
        box:SetEnabled(isLeader)
        box:Update()
    end
    for _, row in ipairs(self.styleRows) do
        local current = TC.db[row.key] or "reel"
        for _, b in ipairs(row.buttons) do b:SetSelected(b.style == current) end
    end
end

function Settings:Toggle()
    self:Build()
    if self.frame:IsShown() then
        self.frame:Hide()
        return
    end
    self.frame:ClearAllPoints()
    local main = ns.UI.frame
    if main and main:IsShown() then
        self.frame:SetPoint("TOPLEFT", main, "TOPRIGHT", 8, 0)
    else
        self.frame:SetPoint("CENTER")
    end
    self.frame:Show()
end
