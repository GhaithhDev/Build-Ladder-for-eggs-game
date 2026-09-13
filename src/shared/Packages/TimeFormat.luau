local TimeFormat = {}

local UNITS = {
	{ seconds = 3600, singular = "hour" },
	{ seconds = 60, singular = "min" },
	{ seconds = 1, singular = "sec" },
}

local function Pluralize(count: number, singular: string): string
	return `{count} {singular}{if count == 1 then "" else "s"}`
end

-- Formats a whole number of seconds as a human-readable duration, e.g.
-- 90 -> "1 min 30 secs", 149 -> "2 mins 29 secs", 8 -> "8 secs",
-- 3661 -> "1 hour 1 min 1 sec". Zero-valued units are omitted, except
-- seconds is always kept when every other unit is also zero (0 -> "0 secs").
-- Negative input is treated as zero rather than wrapping (-1 would otherwise
-- come out as "59 mins 59 secs").
function TimeFormat.FormatDuration(totalSeconds: number): string
	local remaining = math.max(0, math.floor(totalSeconds))
	local parts = {}

	for _, unit in UNITS do
		local count = remaining // unit.seconds
		remaining %= unit.seconds
		if count > 0 then
			table.insert(parts, Pluralize(count, unit.singular))
		end
	end

	if #parts == 0 then
		return Pluralize(0, "sec")
	end

	return table.concat(parts, " ")
end

return TimeFormat
