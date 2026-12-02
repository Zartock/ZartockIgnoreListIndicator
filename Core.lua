-- Zartock Ignore List Indicator
--
-- Draws a big red "X" across the default party and raid frames of anyone who
-- is on your ignore list, and marks ignored players in the group browser.
--
-- Each CompactUnitFrame gets a plain (non-secure) child frame holding the
-- marker, so showing and hiding it works in combat too. Names and GUIDs can be
-- secret values in some situations; then the marker keeps its last known state
-- and is refreshed once they can be read again.

local ADDON_NAME, ns = ...

local CROSS_COLOR = { 1, 0.1, 0.1, 0.85 };
local CROSS_THICKNESS = 4;  -- line width in pixels
local CROSS_INSET = 3;      -- gap between the line ends and the frame's corners
local OUTLINE_COLOR = { 0, 0, 0, 0.8 }; -- dark edge so the X stands out on red health bars
local OUTLINE_WIDTH = 1;

-- Above the health bar and the built-in aura icons.
local MARKER_FRAME_LEVEL_OFFSET = 30;

local markers = setmetatable({}, { __mode = "k" }); -- [CompactUnitFrame] = marker frame
local testMode = false;

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Zartock Ignore List Indicator:|r " .. msg);
end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value);
end

local function IsGroupUnit(unit)
    if type(unit) ~= "string" or IsSecret(unit) then
        return false;
    end

    return unit:match("^party%d+$") ~= nil or unit:match("^raid%d+$") ~= nil;
end

-- Returns true / false, or nil when the game will not tell right now.
local function IsUnitIgnored(unit)
    if not UnitExists(unit) or UnitIsUnit(unit, "player") then
        return false;
    end

    local guid = UnitGUID(unit);
    if guid and not IsSecret(guid) and C_FriendList.IsIgnoredByGuid then
        local ok, ignored = pcall(C_FriendList.IsIgnoredByGuid, guid);
        if ok and not IsSecret(ignored) then
            return ignored and true or false;
        end
    end

    -- Accepts a unit token as well as a name, and copes with realm suffixes.
    local ok, ignored = pcall(C_FriendList.IsIgnored, unit);
    if ok and not IsSecret(ignored) then
        return ignored and true or false;
    end

    return nil;
end

local function CreateMarker(unitFrame)
    local marker = CreateFrame("Frame", nil, unitFrame);
    marker:SetAllPoints(unitFrame);
    marker:SetFrameLevel(unitFrame:GetFrameLevel() + MARKER_FRAME_LEVEL_OFFSET);
    marker:Hide();

    -- One diagonal from corner to corner: a wider dark line underneath, the
    -- red line on top.
    local function Diagonal(from, fromX, fromY, to, toX, toY)
        local outline = marker:CreateLine(nil, "OVERLAY", nil, 0);
        outline:SetColorTexture(unpack(OUTLINE_COLOR));
        outline:SetThickness(CROSS_THICKNESS + OUTLINE_WIDTH * 2);
        outline:SetStartPoint(from, marker, fromX, fromY);
        outline:SetEndPoint(to, marker, toX, toY);

        local line = marker:CreateLine(nil, "OVERLAY", nil, 1);
        line:SetColorTexture(unpack(CROSS_COLOR));
        line:SetThickness(CROSS_THICKNESS);
        line:SetStartPoint(from, marker, fromX, fromY);
        line:SetEndPoint(to, marker, toX, toY);
    end

    local i = CROSS_INSET;
    Diagonal("TOPLEFT", i, -i, "BOTTOMRIGHT", -i, i);
    Diagonal("BOTTOMLEFT", i, i, "TOPRIGHT", -i, -i);

    return marker;
end

local function UpdateUnitFrame(unitFrame)
    if not unitFrame or unitFrame:IsForbidden() then
        return;
    end

    local marker = markers[unitFrame];
    local unit = unitFrame.unit;

    -- This hook also sees nameplates, arena frames and the player's own frame.
    if not IsGroupUnit(unit) then
        if marker then
            marker:Hide();
        end
        return;
    end

    local ignored = testMode or IsUnitIgnored(unit);
    if ignored == nil then
        return; -- cannot tell right now: keep the current state
    end

    if ignored and not marker then
        marker = CreateMarker(unitFrame);
        markers[unitFrame] = marker;
    end

    if marker then
        marker:SetShown(ignored);
    end
end

local function ForEachGroupFrame(func)
    for i = 1, 5 do
        func(_G["CompactPartyFrameMember" .. i]);
    end

    for i = 1, 40 do
        func(_G["CompactRaidFrame" .. i]);
    end

    for group = 1, 8 do
        for member = 1, 5 do
            func(_G["CompactRaidGroup" .. group .. "Member" .. member]);
        end
    end
end

local function UpdateAll()
    ForEachGroupFrame(UpdateUnitFrame);
end

--------------------------------------------------------------------------------
-- Group browser
--------------------------------------------------------------------------------
-- The group browser (Blizzard_GroupFinder_VanillaStyle) loads on demand. Each
-- row is drawn by LFGBrowseSearchEntry_Update and the hover tooltip by
-- LFGBrowseSearchEntryTooltip_UpdateAndShow; both are hooked, so the marks are
-- added right after Blizzard has drawn them.
--
-- A row gets a red tint when anyone in the listing is ignored. An ignored
-- leader's name turns red and is struck through, and a group with an ignored
-- member gets a red X over its group icon. In the tooltip every ignored name
-- is red and struck through.

local BROWSER_ADDON = "Blizzard_GroupFinder_VanillaStyle";
local IGNORED_NAME_COLOR = { 1, 0.15, 0.15 };
local ROW_TINT = { 1, 0, 0, 0.18 };
local GROUP_ICON = "Interface\\RaidFrame\\ReadyCheck-NotReady";

local rowMarks = setmetatable({}, { __mode = "k" });   -- [row] = { tint, icon, strike, ... }
local nameStrikes = setmetatable({}, { __mode = "k" }); -- [FontString] = line texture
local browserHooked = false;

local function IsNameIgnored(name)
    if type(name) ~= "string" or IsSecret(name) or name == "" then
        return false;
    end

    if testMode then
        return true;
    end

    local ok, ignored = pcall(C_FriendList.IsIgnored, name);
    return ok and not IsSecret(ignored) and ignored == true;
end

-- Draws or hides a line through the text of a FontString.
local function SetStruckThrough(fontString, struck)
    local line = nameStrikes[fontString];
    if not struck then
        if line then
            line:Hide();
        end
        return;
    end

    if not line then
        line = fontString:GetParent():CreateTexture(nil, "OVERLAY", nil, 7);
        line:SetColorTexture(unpack(IGNORED_NAME_COLOR));
        line:SetHeight(2);
        line:SetPoint("LEFT", fontString, "LEFT");
        nameStrikes[fontString] = line;
    end

    -- Only as long as the text: a name cut short with "..." keeps its width.
    local width = fontString:GetStringWidth();
    local maxWidth = fontString:GetWidth();
    if maxWidth and maxWidth > 0 and maxWidth < width then
        width = maxWidth;
    end
    line:SetWidth(math.max(width, 1));
    line:Show();
end

-- Returns whether the leader is ignored and whether anyone is.
local function FindIgnoredInListing(resultID, info)
    local leaderIgnored = IsNameIgnored(info.leaderName);
    local anyIgnored = leaderIgnored;

    for i = 1, info.numMembers or 0 do
        if anyIgnored then
            break;
        end
        local ok, member = pcall(C_LFGList.GetSearchResultPlayerInfo, resultID, i);
        if ok and member and IsNameIgnored(member.name) then
            anyIgnored = true;
        end
    end

    return leaderIgnored, anyIgnored;
end

-- fromBlizzard: the row was just drawn by Blizzard, so its name has the
-- normal colour again.
local function MarkRow(row, fromBlizzard)
    local marks = rowMarks[row];
    if marks and fromBlizzard then
        marks.recoloured = false;
    end

    local leaderIgnored, anyIgnored = false, false;
    local resultID = row.resultID;
    local info = resultID and C_LFGList.GetSearchResultInfo(resultID);
    if info and not info.hasSelf then
        leaderIgnored, anyIgnored = FindIgnoredInListing(resultID, info);
    end

    if not anyIgnored and not marks then
        return;
    end

    if not marks then
        marks = {};
        marks.tint = row:CreateTexture(nil, "BACKGROUND", nil, 7);
        marks.tint:SetAllPoints(row);
        marks.tint:SetColorTexture(unpack(ROW_TINT));

        marks.icon = row:CreateTexture(nil, "OVERLAY", nil, 7);
        marks.icon:SetTexture(GROUP_ICON);
        marks.icon:SetSize(16, 16);
        marks.icon:SetPoint("CENTER", row.PartyIcon, "CENTER");

        rowMarks[row] = marks;
    end

    marks.tint:SetShown(anyIgnored);
    -- The group icon is only there for groups; solo rows put the name in its place.
    marks.icon:SetShown(anyIgnored and info.numMembers > 1);

    if leaderIgnored and not marks.recoloured then
        marks.r, marks.g, marks.b = row.Name:GetTextColor();
        row.Name:SetTextColor(unpack(IGNORED_NAME_COLOR));
        marks.recoloured = true;
    elseif not leaderIgnored and marks.recoloured then
        row.Name:SetTextColor(marks.r, marks.g, marks.b);
        marks.recoloured = false;
    end
    SetStruckThrough(row.Name, leaderIgnored);
end

local function MarkTooltip(tooltip)
    local function MarkMember(member)
        if not member or not member.Name then
            return;
        end
        local ignored = member:IsShown() and IsNameIgnored(member.Name:GetText());
        if ignored then
            member.Name:SetTextColor(unpack(IGNORED_NAME_COLOR));
        end
        SetStruckThrough(member.Name, ignored);
    end

    MarkMember(tooltip.Leader);
    if tooltip.memberPool then
        for member in tooltip.memberPool:EnumerateActive() do
            MarkMember(member);
        end
    end
end

-- After the ignore list or test mode changes.
local function MarkVisibleRows()
    local browse = LFGBrowseFrame;
    if not browserHooked or not browse or not browse.ScrollBox or not browse:IsShown() then
        return;
    end

    browse.ScrollBox:ForEachFrame(function(row)
        if row.resultID and row.Name then
            MarkRow(row, false);
        end
    end);
end

local function HookGroupBrowser()
    if browserHooked or not LFGBrowseSearchEntry_Update then
        return;
    end
    browserHooked = true;

    hooksecurefunc("LFGBrowseSearchEntry_Update", function(row)
        if row and row.Name then
            MarkRow(row, true);
        end
    end);

    if LFGBrowseSearchEntryTooltip_UpdateAndShow then
        hooksecurefunc("LFGBrowseSearchEntryTooltip_UpdateAndShow", MarkTooltip);
    end
end

--------------------------------------------------------------------------------
-- Slash command
--------------------------------------------------------------------------------

SLASH_ZARTOCKIGNORELISTINDICATOR1 = "/zii";
SLASH_ZARTOCKIGNORELISTINDICATOR2 = "/zartockignorelistindicator";
SlashCmdList["ZARTOCKIGNORELISTINDICATOR"] = function(msg)
    msg = strtrim(msg or ""):lower();

    if msg == "test" then
        testMode = not testMode;
        UpdateAll();
        MarkVisibleRows();
        Print(testMode and "test mode on: every group member and every group browser listing is marked." or "test mode off.");
    elseif msg == "list" then
        local found = false;
        ForEachGroupFrame(function(unitFrame)
            local marker = unitFrame and markers[unitFrame];
            if marker and marker:IsShown() and not testMode then
                local name = UnitName(unitFrame.unit);
                if name and not IsSecret(name) then
                    Print("ignored in group: " .. name);
                    found = true;
                end
            end
        end);
        if not found then
            Print("nobody in your group is on your ignore list.");
        end
    else
        Print("/zii test - mark every group member and group browser listing, to check how it looks");
        Print("/zii list - name the ignored people in your group");
    end
end;

--------------------------------------------------------------------------------
-- Startup
--------------------------------------------------------------------------------

local events = CreateFrame("Frame");
events:RegisterEvent("ADDON_LOADED");
events:RegisterEvent("PLAYER_ENTERING_WORLD");
events:RegisterEvent("GROUP_ROSTER_UPDATE");
events:RegisterEvent("IGNORELIST_UPDATE");
events:RegisterEvent("UNIT_NAME_UPDATE");
events:RegisterEvent("PLAYER_REGEN_ENABLED"); -- secret values usually clear after combat

events:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            hooksecurefunc("CompactUnitFrame_SetUnit", UpdateUnitFrame);
            hooksecurefunc("CompactUnitFrame_UpdateUnitEvents", UpdateUnitFrame);
            HookGroupBrowser(); -- in case the group browser loaded first
        elseif arg1 == BROWSER_ADDON then
            HookGroupBrowser();
        end

        if browserHooked then
            events:UnregisterEvent("ADDON_LOADED");
        end
    else
        UpdateAll();
        if event == "IGNORELIST_UPDATE" then
            MarkVisibleRows();
        end
    end
end);
