-- The two controls of the filter bars, one look for both: a dropdown that opens a small menu of
-- choices or checkboxes, and a text box. Same dark box, same border, same height.

local _, ns = ...

local HEIGHT = 22
local BOX = {
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = false, edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BORDER = { 0.5, 0.5, 0.5 }
local BORDER_HOVER = { 1, 0.82, 0 }

local function styleBox(f)
    f:SetBackdrop(BOX)
    f:SetBackdropColor(0, 0, 0, 0.6)
    f:SetBackdropBorderColor(unpack(BORDER))
end

---------------------------------------------------------------------------
-- Menu: one for the whole addon, opened under the dropdown that asks for it.
---------------------------------------------------------------------------
local ROW = 18
local menu = CreateFrame("Frame", "CaisseFaveurMenu", UIParent, "BackdropTemplate")
menu:SetFrameStrata("FULLSCREEN_DIALOG")
menu:SetClampedToScreen(true)
menu:EnableMouse(true)
menu:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
})
menu:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
menu:SetBackdropBorderColor(unpack(BORDER))
menu:Hide()
tinsert(UISpecialFrames, "CaisseFaveurMenu") -- Escape closes it

-- A click anywhere else closes it. The dropdown that owns it toggles it itself.
if pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN") then
    menu:SetScript("OnEvent", function(self)
        if self:IsShown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then
            self:Hide()
        end
    end)
end
menu:SetScript("OnHide", function(self)
    if self.owner then self.owner:SetBackdropBorderColor(unpack(BORDER)) end
    self.owner = nil
end)

local menuRows = {}
local function menuRow(i)
    local row = menuRows[i]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(ROW)
    row:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW)
    row:SetPoint("RIGHT", -6, 0)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    -- Checkboxes get an empty box under the check; choices only the check.
    row.box = row:CreateTexture(nil, "ARTWORK")
    row.box:SetSize(ROW, ROW)
    row.box:SetPoint("LEFT")
    row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
    row.check = row:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(ROW, ROW)
    row.check:SetPoint("LEFT")
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.text:SetPoint("LEFT", ROW + 4, 0)
    row.text:SetJustifyH("LEFT")
    row:SetScript("OnEnter", function(self)
        if not self.item.tooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.item.text)
        GameTooltip:AddLine(self.item.tooltip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    row:SetScript("OnClick", function(self)
        local owner = menu.owner
        self.item.onClick()
        -- A choice closes the menu; a checkbox leaves it open for the next one.
        if self.item.choice then menu:Hide() elseif owner then owner:ShowMenu() end
        if owner and owner.onChange then owner.onChange() end
    end)
    menuRows[i] = row
    return row
end

---------------------------------------------------------------------------
-- Dropdown: a box with its current value and an arrow.
-- items() returns { { text, checked, onClick, choice = true for one-of-several, tooltip }, ... }
---------------------------------------------------------------------------
function ns.CreateDropdown(parent, width, label, items, onChange)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, HEIGHT)
    styleBox(b)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetPoint("RIGHT", -18, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b.arrow = b:CreateTexture(nil, "OVERLAY")
    b.arrow:SetSize(12, 12)
    b.arrow:SetPoint("RIGHT", -5, 0)
    b.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    if b.arrow.SetRotation then b.arrow:SetRotation(-math.pi / 2) end -- points down
    b.onChange = onChange

    function b:Update()
        self.text:SetText(label())
    end

    function b:ShowMenu()
        local list = items()
        local widest = self:GetWidth() - 12
        for i, item in ipairs(list) do
            local row = menuRow(i)
            row.item = item
            row.text:SetText(item.text)
            row.box:SetShown(not item.choice)
            row.check:SetShown(item.checked and true or false)
            row:Show()
            widest = math.max(widest, row.text:GetStringWidth() + ROW + 12)
        end
        for i = #list + 1, #menuRows do menuRows[i]:Hide() end
        menu:SetSize(widest + 12, #list * ROW + 12)
        menu:ClearAllPoints()
        menu:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -2)
        if menu.owner and menu.owner ~= self then menu.owner:SetBackdropBorderColor(unpack(BORDER)) end
        menu.owner = self
        self:SetBackdropBorderColor(unpack(BORDER_HOVER))
        menu:Show()
    end

    b:SetScript("OnClick", function(self)
        if menu:IsShown() and menu.owner == self then menu:Hide() else self:ShowMenu() end
    end)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(BORDER_HOVER)) end)
    b:SetScript("OnLeave", function(self)
        if menu.owner ~= self then self:SetBackdropBorderColor(unpack(BORDER)) end
    end)
    -- Hiding the tab or the window closes its menu.
    b:SetScript("OnHide", function(self) if menu.owner == self then menu:Hide() end end)
    return b
end

---------------------------------------------------------------------------
-- Text box, with a grey hint shown while it's empty. Escape empties it, Enter leaves it.
---------------------------------------------------------------------------
function ns.CreateInputBox(parent, width, placeholder, onChange)
    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width, HEIGHT)
    styleBox(box)
    box:SetFontObject(GameFontHighlightSmall)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetAutoFocus(false)
    box.placeholder = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    box.placeholder:SetPoint("LEFT", 8, 0)
    box.placeholder:SetText(placeholder or "")

    local function updatePlaceholder(self)
        self.placeholder:SetShown(self:GetText() == "" and not self:HasFocus())
    end
    box:SetScript("OnTextChanged", function(self, userInput)
        updatePlaceholder(self)
        onChange(self:GetText() or "", userInput)
    end)
    box:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(unpack(BORDER_HOVER))
        updatePlaceholder(self)
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(unpack(BORDER))
        updatePlaceholder(self)
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    return box
end
