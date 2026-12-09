-- A letter tap used to rebuild the whole layout (26+ keyboard Buttons) just
-- to shade one key. Mid-round it now recolors the key in place
-- (KeyboardWidget:setKeyColor) and repaints the word and gallows; only the
-- end of a round, which adds "New game" under the keyboard, rebuilds.
local DIR = debug.getinfo(1, "S").source:sub(2):match("(.*[/\\])") or "./"

describe("letter tap", function()
    local saved = {}
    local events

    local function stub()
        return setmetatable({}, {
            __index = function(t, k) local s = stub(); rawset(t, k, s); return s end,
            __call  = function(_, a, b) if b ~= nil then return b end return a end,
        })
    end
    local function stubSearcher(name) return function() return stub() end, name end

    local Screen

    setup(function()
        saved.path = package.path
        package.path = DIR .. "common/?.lua;" .. package.path
        saved.loaded = {}
        for k, v in pairs(package.loaded) do saved.loaded[k] = v end
        for k in pairs(saved.loaded) do
            if type(k) == "string" and k:sub(1, #DIR) == DIR then package.loaded[k] = nil end
        end
        for _, name in ipairs({ "screen_base", "menu_helper", "i18n", "party" }) do
            package.loaded[name] = stub()
        end
        package.loaded["ffi/blitbuffer"] = { COLOR_GRAY_D = "light", COLOR_GRAY_9 = "dark" }
        package.loaded["ui/uimanager"] = setmetatable({
            widgetRepaint = function(_, w) events[#events + 1] = { "repaint", w } end,
            setDirty = function(_, w) events[#events + 1] = { "dirty", w } end,
        }, { __index = function() return function() end end })
        local searchers = package.searchers or package.loaders
        searchers[#searchers + 1] = stubSearcher
        Screen = dofile(DIR .. "screen.lua")
    end)

    teardown(function()
        local searchers = package.searchers or package.loaders
        for i = #searchers, 1, -1 do
            if searchers[i] == stubSearcher then table.remove(searchers, i) end
        end
        for k in pairs(package.loaded) do
            if saved.loaded[k] == nil then package.loaded[k] = nil end
        end
        for k, v in pairs(saved.loaded) do package.loaded[k] = v end
        package.path = saved.path
    end)

    before_each(function() events = {} end)

    -- The board's guess rules, on a fixed word.
    local function fakeBoard(secret, max_wrong)
        local b = { secret = secret, guessed = {}, wrong = 0, won = false, lost = false }
        function b:maxWrong() return max_wrong end
        function b:serialize() return {} end
        function b:guess(l)
            if self.won or self.lost then return "done" end
            if self.guessed[l] then return "already" end
            self.guessed[l] = true
            if self.secret:find(l, 1, true) then
                for i = 1, #self.secret do
                    if not self.guessed[self.secret:sub(i, i)] then return "correct" end
                end
                self.won = true
                return "win"
            end
            self.wrong = self.wrong + 1
            if self.wrong >= max_wrong then self.lost = true; return "lose" end
            return "wrong"
        end
        return b
    end

    local function newScreen(board)
        local bw = { paint_rect = { x = 0, y = 0, w = 10, h = 10 } }
        local scr = setmetatable({
            board  = board,
            plugin = { saveState = function() end },
            board_widget = bw,
            keyboard_widget = {
                setKeyColor = function(_, k, color) events[#events + 1] = { "key", k, color } end,
            },
        }, { __index = Screen })
        scr.buildLayout  = function() events[#events + 1] = { "build" } end
        scr.updateStatus = function() events[#events + 1] = { "status" } end
        return scr, bw
    end

    local function count(kind)
        local n = 0
        for _, e in ipairs(events) do if e[1] == kind then n = n + 1 end end
        return n
    end

    it("a hit mid-round shades the key and repaints the board, no rebuild", function()
        local scr, bw = newScreen(fakeBoard("CAT", 6))
        scr:onLetterTap("A")
        assert.are.equal(0, count("build"))
        assert.are.same({ "key", "A", "light" }, events[1])
        assert.are.same({ "repaint", bw }, events[2])
        assert.are.equal(0, count("status"))
    end)

    it("a miss mid-round shades the key and updates the status, no rebuild", function()
        local scr = newScreen(fakeBoard("CAT", 6))
        scr:onLetterTap("Z")
        assert.are.equal(0, count("build"))
        assert.are.same({ "key", "Z", "dark" }, events[1])
        assert.are.equal(1, count("status"))
    end)

    it("the end of the round rebuilds (New game appears)", function()
        local scr = newScreen(fakeBoard("AA", 6))
        scr:onLetterTap("A")
        assert.are.equal(1, count("build"))
        events = {}
        scr = newScreen(fakeBoard("CAT", 1))
        scr:onLetterTap("Z")
        assert.are.equal(1, count("build"))
    end)

    it("a letter already guessed does nothing", function()
        local scr = newScreen(fakeBoard("CAT", 6))
        scr:onLetterTap("A")
        events = {}
        scr:onLetterTap("A")
        assert.are.same({}, events)
    end)

    it("rebuilds when the keyboard can't recolor a key (older game-common)", function()
        local scr = newScreen(fakeBoard("CAT", 6))
        scr.keyboard_widget = {}
        scr:onLetterTap("A")
        assert.are.equal(1, count("build"))
    end)
end)
