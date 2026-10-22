-- Dates, where every edge is a real date somebody will open the calendar on.
--
-- The module is noon-based on purpose: arithmetic done at midnight skips or repeats a calendar day
-- across a DST transition. And `from_string` REJECTS an impossible date rather than normalising it
-- (2026-02-30 is not 2026-03-02), because the boundary must not silently move an entry.

local model = require("lvim-calendar.model")

describe("lvim-calendar.model.is_leap")

it("follows the Gregorian rule, including the century exceptions", function()
    eq(true, model.is_leap(2024), "divisible by four")
    eq(false, model.is_leap(2023))
    eq(false, model.is_leap(1900), "a century year is not a leap year")
    eq(true, model.is_leap(2000), "unless it is divisible by 400")
    eq(false, model.is_leap(2100))
end)

describe("lvim-calendar.model.days_in_month")

it("knows every month's length", function()
    eq(31, model.days_in_month(2026, 1))
    eq(28, model.days_in_month(2026, 2))
    eq(31, model.days_in_month(2026, 3))
    eq(30, model.days_in_month(2026, 4))
    eq(30, model.days_in_month(2026, 9))
    eq(31, model.days_in_month(2026, 12))
end)

it("gives February its extra day in a leap year", function()
    eq(29, model.days_in_month(2024, 2))
    eq(29, model.days_in_month(2000, 2))
    eq(28, model.days_in_month(1900, 2))
end)

describe("lvim-calendar.model.weekday")

it("counts Monday as 1 and Sunday as 7", function()
    -- 2026-10-22 is a Thursday; 2026-10-25 a Sunday; 2026-10-26 a Monday.
    eq(4, model.weekday({ y = 2026, m = 10, d = 22 }))
    eq(7, model.weekday({ y = 2026, m = 10, d = 25 }), "Sunday wraps to 7, not 0")
    eq(1, model.weekday({ y = 2026, m = 10, d = 26 }))
end)

describe("lvim-calendar.model.cmp")

it("orders two dates", function()
    eq(-1, model.cmp({ y = 2026, m = 1, d = 1 }, { y = 2026, m = 1, d = 2 }))
    eq(1, model.cmp({ y = 2026, m = 2, d = 1 }, { y = 2026, m = 1, d = 31 }), "a month beats a day")
    eq(1, model.cmp({ y = 2027, m = 1, d = 1 }, { y = 2026, m = 12, d = 31 }), "a year beats a month")
    eq(0, model.cmp({ y = 2026, m = 5, d = 5 }, { y = 2026, m = 5, d = 5 }))
end)

describe("lvim-calendar.model.to_string / from_string")

it("round-trips an ISO date", function()
    local date = { y = 2026, m = 3, d = 7 }
    eq("2026-03-07", model.to_string(date), "single digits are padded")
    eq(date, model.from_string("2026-03-07"))
end)

it("rejects an impossible date instead of moving it", function()
    eq(nil, model.from_string("2026-02-30"), "February has 28 days in 2026")
    eq(nil, model.from_string("2026-13-01"), "there is no thirteenth month")
    eq(nil, model.from_string("2026-00-10"))
    eq(nil, model.from_string("2026-01-00"))
    eq(nil, model.from_string("2026-04-31"), "April has thirty days")
end)

it("accepts the 29th of February only in a leap year", function()
    eq({ y = 2024, m = 2, d = 29 }, model.from_string("2024-02-29"))
    eq(nil, model.from_string("2026-02-29"))
end)

it("rejects anything that is not an ISO date", function()
    eq(nil, model.from_string("7 March 2026"))
    eq(nil, model.from_string("2026-3-7"), "the parts must be padded")
    eq(nil, model.from_string(""))
    eq(nil, model.from_string(nil))
    eq(nil, model.from_string(20260307))
end)

describe("lvim-calendar.model.shift_days")

it("moves forward and back within a month", function()
    eq({ y = 2026, m = 10, d = 25 }, model.shift_days({ y = 2026, m = 10, d = 22 }, 3))
    eq({ y = 2026, m = 10, d = 19 }, model.shift_days({ y = 2026, m = 10, d = 22 }, -3))
    eq({ y = 2026, m = 10, d = 22 }, model.shift_days({ y = 2026, m = 10, d = 22 }, 0))
end)

it("crosses a month boundary", function()
    eq({ y = 2026, m = 11, d = 1 }, model.shift_days({ y = 2026, m = 10, d = 31 }, 1))
    eq({ y = 2026, m = 10, d = 31 }, model.shift_days({ y = 2026, m = 11, d = 1 }, -1))
end)

it("crosses a year boundary", function()
    eq({ y = 2027, m = 1, d = 1 }, model.shift_days({ y = 2026, m = 12, d = 31 }, 1))
    eq({ y = 2026, m = 12, d = 31 }, model.shift_days({ y = 2027, m = 1, d = 1 }, -1))
end)

it("lands on the 29th of February in a leap year and skips it otherwise", function()
    eq({ y = 2024, m = 2, d = 29 }, model.shift_days({ y = 2024, m = 2, d = 28 }, 1))
    eq({ y = 2026, m = 3, d = 1 }, model.shift_days({ y = 2026, m = 2, d = 28 }, 1))
end)

it("never skips or repeats a day across a DST change", function()
    -- The reason the arithmetic is noon-based. Europe switches on the last Sunday of March and of
    -- October; stepping one day at a time across both must visit every calendar day exactly once.
    for _, start in ipairs({ { y = 2026, m = 3, d = 27 }, { y = 2026, m = 10, d = 23 } }) do
        local date = start
        local seen = {}
        for _ = 1, 5 do
            local key = model.to_string(date)
            eq(nil, seen[key], "visited " .. key .. " twice")
            seen[key] = true
            date = model.shift_days(date, 1)
        end
        eq(5, vim.tbl_count(seen))
    end
end)

it("walks a whole year day by day and arrives where the calendar says", function()
    local date = { y = 2024, m = 1, d = 1 }
    for _ = 1, 366 do -- 2024 is a leap year
        date = model.shift_days(date, 1)
    end
    eq({ y = 2025, m = 1, d = 1 }, date)
end)

describe("lvim-calendar.model.iso_week")

it("numbers the weeks of an ordinary year", function()
    eq(1, model.iso_week({ y = 2026, m = 1, d = 1 }), "2026-01-01 is a Thursday, so week 1")
    eq(43, model.iso_week({ y = 2026, m = 10, d = 22 }))
    eq(53, model.iso_week({ y = 2026, m = 12, d = 31 }), "2026 is a 53-week year")
end)

it("gives the early January days that belong to last year its week number", function()
    -- 2027-01-01 is a Friday: ISO puts it in the last week of 2026.
    eq(53, model.iso_week({ y = 2027, m = 1, d = 1 }))
    -- 2022-01-01 is a Saturday: the last week of 2021.
    eq(52, model.iso_week({ y = 2022, m = 1, d = 1 }))
end)

it("gives the late December days that belong to next year week 1", function()
    -- 2024-12-30 is a Monday and starts ISO week 1 of 2025.
    eq(1, model.iso_week({ y = 2024, m = 12, d = 30 }))
end)

it("counts 52 or 53 weeks, and knows which years have 53", function()
    eq(53, model.iso_weeks_in_year(2026), "2026 starts on a Thursday")
    eq(53, model.iso_weeks_in_year(2020), "a leap year ending on a Thursday")
    eq(52, model.iso_weeks_in_year(2025))
    eq(52, model.iso_weeks_in_year(2024))
end)

it("never answers outside 1..53", function()
    local date = { y = 2019, m = 12, d = 20 }
    for _ = 1, 400 do
        local w = model.iso_week(date)
        truthy(w >= 1 and w <= 53, model.to_string(date) .. " got week " .. w)
        date = model.shift_days(date, 1)
    end
end)

describe("lvim-calendar.model.month_grid")

it("builds full weeks of seven, padded from the neighbouring months", function()
    local weeks = model.month_grid(2026, 10, "monday")
    for i, row in ipairs(weeks) do
        eq(7, #row, "row " .. i .. " is not a full week")
    end
    eq(true, weeks[1][1].other or weeks[1][1].date.d == 1, "the first cell is padding or the 1st")
end)

it("spans the month's real number of weeks, never a fixed six", function()
    -- February 2026 starts on a Sunday and has 28 days: with Monday first it spans five rows;
    -- February 2021 started on a Monday and spans exactly four.
    eq(4, #model.month_grid(2021, 2, "monday"), "a four-week February must not render phantom rows")
    truthy(#model.month_grid(2026, 10, "monday") <= 6)
end)

it("marks the padding cells as belonging to another month", function()
    local weeks = model.month_grid(2026, 10, "monday")
    local own, other = 0, 0
    for _, row in ipairs(weeks) do
        for _, cell in ipairs(row) do
            if cell.other then
                other = other + 1
            else
                own = own + 1
                eq(10, cell.date.m, "a cell of this month must carry this month")
            end
        end
    end
    eq(31, own, "October has 31 days of its own")
    eq(#weeks * 7 - 31, other)
end)

it("starts the week where the config says", function()
    local monday = model.month_grid(2026, 10, "monday")
    local sunday = model.month_grid(2026, 10, "sunday")
    eq(1, model.weekday(monday[1][1].date), "the first column is a Monday")
    eq(7, model.weekday(sunday[1][1].date), "or a Sunday")
end)

describe("lvim-calendar.model.parse_goto")

local BASE = { y = 2026, m = 10, d = 22 }

it("takes today in any of its spellings", function()
    for _, s in ipairs({ "", "t", "today", "TODAY", " t " }) do
        eq(model.today(), model.parse_goto(s, BASE), "for " .. vim.inspect(s))
    end
end)

it("takes a relative offset in days and weeks", function()
    eq({ y = 2026, m = 10, d = 25 }, model.parse_goto("+3d", BASE))
    eq({ y = 2026, m = 10, d = 15 }, model.parse_goto("-1w", BASE))
    eq({ y = 2026, m = 10, d = 25 }, model.parse_goto("+3D", BASE), "case does not matter")
end)

it("takes an absolute date", function()
    eq({ y = 2026, m = 7, d = 6 }, model.parse_goto("06.07.2026", BASE))
    eq({ y = 2026, m = 7, d = 6 }, model.parse_goto("6/7/2026", BASE))
end)

it("takes a date with no year as this year's", function()
    eq({ y = 2026, m = 7, d = 6 }, model.parse_goto("06.07", BASE))
end)

it("says nothing for something unparseable or impossible", function()
    eq(nil, model.parse_goto("gibberish", BASE))
    eq(nil, model.parse_goto("30.02.2026", BASE), "February has no thirtieth")
    eq(nil, model.parse_goto("+3x", BASE), "x is not a unit")
end)
