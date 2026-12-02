-- Zartock Ignore List Indicator
--
-- Draws a big red "X" across the default party and raid frames of anyone who
-- is on your ignore list.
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
-- Slash command
--------------------------------------------------------------------------------

SLASH_ZARTOCKIGNORELISTINDICATOR1 = "/zii";
SLASH_ZARTOCKIGNORELISTINDICATOR2 = "/zartockignorelistindicator";
SlashCmdList["ZARTOCKIGNORELISTINDICATOR"] = function(msg)
    msg = strtrim(msg or ""):lower();

    if msg == "test" then
        testMode = not testMode;
        UpdateAll();
        Print(testMode and "test mode on: every group member is marked." or "test mode off.");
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
        Print("/zii test - mark every group member, to check how it looks");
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
        if arg1 ~= ADDON_NAME then
            return;
        end

        events:UnregisterEvent("ADDON_LOADED");

        hooksecurefunc("CompactUnitFrame_SetUnit", UpdateUnitFrame);
        hooksecurefunc("CompactUnitFrame_UpdateUnitEvents", UpdateUnitFrame);
    else
        UpdateAll();
    end
end);
