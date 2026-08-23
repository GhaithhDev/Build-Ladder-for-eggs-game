--[[
	BigNumber - mantissa/exponent big-number type for idle-game-scale currency math,
	the same representation break_infinity.js/break_eternity.js popularized for this
	genre. A BigNumber is just two plain doubles (mantissa normalized to [1, 10), plus
	an exponent), giving ~15-17 significant digits of precision across a huge range at
	the cost of two plain numbers - trivially ProfileStore-safe, unlike an
	arbitrary-precision integer library.
]]

local BigNumber = {}

export type BigNumber = { mantissa: number, exponent: number }

-- Above this exponent gap, adding the smaller BigNumber can't move the larger one's
-- mantissa at all (double precision is ~15-17 significant digits) - skip the work.
local INSIGNIFICANT_EXPONENT_GAP = 17

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function BigNumber.FromParts(mantissa: number, exponent: number): BigNumber
	if mantissa == 0 then
		return { mantissa = 0, exponent = 0 }
	end

	local shift = math.floor(math.log10(math.abs(mantissa)))
	mantissa = mantissa / (10 ^ shift)
	exponent += shift

	-- Correct float-error edge cases (e.g. mantissa landing on 9.9999999... or
	-- 0.9999999... after the shift above).
	if math.abs(mantissa) >= 10 then
		mantissa /= 10
		exponent += 1
	elseif math.abs(mantissa) < 1 then
		mantissa *= 10
		exponent -= 1
	end

	return { mantissa = mantissa, exponent = exponent }
end

function BigNumber.New(n: number): BigNumber
	return BigNumber.FromParts(n, 0)
end

function BigNumber.Zero(): BigNumber
	return { mantissa = 0, exponent = 0 }
end

-- Accepts either a BigNumber or a legacy plain Lua number (migration guard - a
-- profile saved before Cash became a BigNumber still has a plain number on disk;
-- profile:Reconcile() only fills missing keys, it won't retype an existing one).
function BigNumber.FromAny(value: number | BigNumber): BigNumber
	if type(value) == "number" then
		return BigNumber.New(value)
	end
	return value
end

function BigNumber.Add(a: BigNumber, b: BigNumber): BigNumber
	if a.mantissa == 0 then
		return b
	end
	if b.mantissa == 0 then
		return a
	end

	local bigger, smaller = a, b
	if smaller.exponent > bigger.exponent then
		bigger, smaller = smaller, bigger
	end

	if bigger.exponent - smaller.exponent > INSIGNIFICANT_EXPONENT_GAP then
		return bigger
	end

	local alignedMantissa = smaller.mantissa / (10 ^ (bigger.exponent - smaller.exponent))
	return BigNumber.FromParts(bigger.mantissa + alignedMantissa, bigger.exponent)
end

-- Compact display string: plain integer under 1000, then K/M/B/T/... suffixes (2
-- decimal places), falling back to scientific notation once the suffix table runs out.
function BigNumber.Format(n: BigNumber): string
	if n.exponent < 3 then
		return tostring(math.floor(n.mantissa * (10 ^ n.exponent)))
	end

	local suffixIndex = math.floor(n.exponent / 3)
	if suffixIndex <= #SUFFIXES then
		local scaledMantissa = n.mantissa * (10 ^ (n.exponent % 3))
		return string.format("%.2f%s", scaledMantissa, SUFFIXES[suffixIndex])
	end

	return string.format("%.2fe%d", n.mantissa, n.exponent)
end

return BigNumber
