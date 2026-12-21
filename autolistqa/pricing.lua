-- Synthetic copper values. No Auctionator database or live AH is needed.
local A = ...
local item = { id=123, qty=10, vendor=100, cost=0, dep=200,
               median=1000, price=1000, age=0, days=4 }
local book = { low=1000, second=1010, depth=10, own=false, tick=1 }
local rules = { cut=5, discount=5, margin=10, minGain=100, floor=80,
                money=1000000, reserve=10000 }
local missing = {}
local function copy(base, changes)
    local out = {}
    for k, v in pairs(base) do out[k] = v end
    for k, v in pairs(changes or {}) do
        if v == missing then out[k] = nil else out[k] = v end
    end
    return out
end

local count = 0
local function check(name, expected, row, market, settings)
    local input, live, cfg = copy(item, row), copy(book, market), copy(rules, settings)
    local q, reason = A.Quote(input, live, cfg)
    if not expected then
        assert(q == nil, name .. " should hold")
        assert(type(reason) == "string" and reason:find("%S"), name .. " needs a reason")
    else
        assert(q, name .. " held unexpectedly: " .. tostring(reason))
        for field, wanted in pairs(expected) do
            assert(q[field] == wanted, ("%s: expected %s=%s, got %s"):format(
                name, field, tostring(wanted), tostring(q[field])))
        end
        assert(q.unit % live.tick == 0, name .. " invalid price tick")
        local discount = 100 * (live.low - q.unit)
        assert(discount >= 5 * live.low and discount <= 10 * live.low, name .. " outside 5-10%")
        assert(q.gross == q.unit * input.qty, name .. " incorrect quantity")
        assert(q.gain == q.net - math.max(input.cost, input.vendor, input.de or 0) * input.qty - input.dep,
            name .. " incorrect basis or deposit")
    end
    count = count + 1
end

check("vendor baseline", {unit=950, gross=9500, net=9025, gain=7825})
check("fractional cut rounds down", {gross=951,net=904}, {qty=1}, {low=1002})
check("15% fee", {net=8075, gain=6875}, nil, nil, {cut=15})
check("cost exceeds vendor", {gain=3825}, {cost=500})
check("vendor exceeds cost", {gain=7825}, {cost=10})
check("cost exceeds proceeds", false, {cost=1000})
check("vendor exceeds proceeds", false, {vendor=1000})
check("zero vendor value", {gain=8825}, {vendor=0})
check("cash exactly covers reserve", {unit=950}, nil, nil, {money=10200})
check("one copper into reserve", false, nil, nil, {money=10199})
check("minimum gain met", {gain=7825}, nil, nil, {minGain=7825})
check("one copper below minimum", false, nil, nil, {minGain=7826})
check("10% margin", {gain=800}, {cost=800, dep=225})
check("below 10% margin", false, {cost=800, dep=226})
check("do not relax chosen discount", false, {cost=800, dep=225}, nil, {discount=10})

check("oldest usable sample", {unit=950}, {age=2, days=3})
check("stale sample", false, {age=3})
check("too few days", false, {days=2})
check("no median", false, {median=missing})
check("no recent price", false, {price=missing})
check("at 80% of median", {unit=900}, {median=1125}, nil, {discount=10})
check("below 80% of median", false, {median=1126}, nil, {discount=10})
check("no live buyout", false, nil, {low=missing})
check("own auction", false, nil, {own=true})
check("live price takes priority", {unit=1140}, nil, {low=1200, second=1210})
check("no second price", {unit=950}, nil, {second=missing})
check("inflated market", false, nil, {low=2001, second=2010})
check("isolated low", false, nil, {depth=1, second=1400})
check("exactly 75% of second", {unit=855}, nil, {low=900, depth=1, second=1200})

check("below discount range", false, nil, nil, {discount=4})
check("above discount range", false, nil, nil, {discount=11})
check("preferred discount", {unit=930}, nil, nil, {discount=7})
check("only valid silver tick", {unit=1000}, nil, {low=1100, second=1200, tick=100})
check("no valid silver tick", false, nil, {low=1050, second=1100, tick=100})
check("no valid copper tick", false, {median=9, price=9, vendor=0, dep=0, qty=100},
    {low=9, second=10})

check("recent trend higher than long median", false, {recent=1200})
check("sharp drop since last scan", false, {price=1300})
check("strict mode without cost", false, nil, nil, {strict=true})
check("strict mode with cost", {gain=3825}, {cost=500}, nil, {strict=true})
check("protected item", false, {block="Protected"})
check("nothing beyond reserve", false, {qty=0})
check("fractional quantity", false, {qty=1.5})
check("unknown vendor price", false, {vendor=missing})
check("missing deposit", false, {dep=missing})
check("negative basis", false, {cost=-1})
check("future scan", false, {age=-1})
check("invalid price", false, {price=0/0})
check("gross out of range", false, {qty=100000, median=2000000, price=2000000},
    {low=2000000, second=missing})
check("unknown owner", false, nil, {own=missing})
check("invalid tick", false, nil, {tick=0})
check("invalid depth", false, nil, {depth=0})
check("unordered prices", false, nil, {second=999})
check("non-finite buyout", false, nil, {low=math.huge})
check("unsupported fee", false, nil, nil, {cut=0})
check("invalid cash reserve", false, nil, nil, {reserve=-1})

check("known zero DE value", {gain=7825}, {de=0})
check("unknown DE value", false, {deUnknown=true})
check("invalid DE value", false, {de=-1})
check("DE exceeds AH", false, {de=1000})
check("DE ties AH", false, {qty=1, de=903, dep=0})
check("DE basis per unit", {de=500, basis=5000, gain=3825}, {de=500, cost=250})
check("cost still beats DE", {basis=6000, gain=2825}, {de=500, cost=600})
check("vendor still beats DE", {basis=7000, gain=1825}, {de=500, vendor=700})
check("DE margin exactly met", {gain=800}, {de=800, dep=225})
check("DE margin short by one copper", false, {de=800, dep=226})

-- A material at a 950c ask yields 903c for one or 1805c for two.
local function material(name, low, tick, units, expected, settings)
    local net = A.MaterialNet(low, tick, units, copy(rules, settings))
    assert(net == expected or (net and expected and math.abs(net - expected) < 1e-9),
        name .. " incorrect material net: " .. tostring(net))
    count = count + 1
end
material("one unit", 1000, 1, 1, 903)
material("two units", 1000, 1, 2, 1805/2)
material("mean of whole outcomes", 1000, 1, 1.5, (903+1805)/3)
material("higher fee", 1000, 1, 1.5, (808+1615)/3, {cut=15})
material("whole silver ask", 1100, 100, 3.5, 950)
material("no valid ask", 1050, 100, 1, nil)
material("no yield", 1000, 1, 0, nil)

local function compare(name, row, net, strength, tick, settings)
    local input = copy(item, row)
    local result = A.VendorComparison(input, copy(rules, settings), tick or 1)
    if net then
        assert(result and result.net == net, name .. " incorrect AH payout")
        assert(result.vendor == input.vendor * input.qty, name .. " incorrect vendor payout")
        assert(result.strength == strength or
            (strength and result.strength and math.abs(result.strength - strength) < 1e-9),
            name .. " incorrect warning intensity: " .. tostring(result.strength))
    else
        assert(result == nil, name .. " should not compare")
    end
    count = count + 1
end

-- A 1108c low permits a 1052c ask, leaving exactly 1000c after the 52c cut.
compare("one copper outside", {qty=1, price=1108, vendor=949}, 1000, nil)
compare("inclusive 95% threshold", {qty=1, price=1108, vendor=950}, 1000, 0)
compare("halfway to parity", {qty=1, price=1108, vendor=975}, 1000, 0.5)
compare("equal payouts", {qty=1, price=1108, vendor=1000}, 1000, 1)
compare("vendor wins", {qty=1, price=1108, vendor=1200}, 1000, 1)
compare("live replaces scan", {qty=1, live=1108, vendor=975}, 1000, 0.5)
compare("quote overrides estimate", {qty=1, live=1108, vendor=975, quote={net=1200}}, 1200, nil)
compare("held silver tick ignores cost and deposit",
    {hold="Below unit cost", price=1100, vendor=950, cost=1500, dep=500}, 9500, 1, 100)
compare("round fee once per stack", {vendor=0}, 9025, nil)
compare("15% commission", {vendor=810}, 8075, 1, 1, {cut=15})
compare("10% undercut", {vendor=855}, 8550, 1, 1, {discount=10})
compare("no legal ask", {price=1050}, nil, nil, 100)
compare("no vendor data", {vendor=missing})
compare("no AH data", {price=missing})
compare("all units reserved", {qty=0})
compare("invalid units", {qty=1.5})

local function advice(name, row, expected, settings)
    local r, cfg = copy(item, row), copy(rules, settings)
    local result, reason = A.Advice(r, A.VendorComparison(r, cfg, 1), cfg)
    assert(result == expected, ("%s: expected %s, got %s (%s)"):format(
        name, expected, tostring(result), tostring(reason)))
    assert(result == "AH" or (type(reason) == "string" and reason:find("%S")),
        name .. " needs a reason")
    assert(not r.quote, name .. " advice must not authorize a post")
    count = count + 1
end
advice("AH clears all alternatives", {de=500}, "AH")
advice("vendor beats both", {vendor=1000, de=920}, "Vendor")
advice("certain vendor ties DE", {vendor=1000, de=1000}, "Vendor")
advice("DE wins decisively", {de=1000}, "Disenchant")
advice("DE barely beats AH", {de=920}, "Review")
advice("vendor within 5% of DE", {vendor=950, de=1000}, "Review")
advice("vendor outside 5% of DE", {vendor=949, de=1000}, "Disenchant")
advice("vendor close even at 95%", {qty=1, price=1108, vendor=950}, "Vendor close")
advice("vendor close but cost higher", {vendor=880, cost=950}, "Hold")
advice("vendor close but DE higher", {vendor=880, de=895}, "Hold")
advice("cost exceeds AH and DE", {de=1000, cost=1200}, "Hold")
advice("unknown DE", {deUnknown=true}, "Hold")
advice("profit margin over DE too low", {de=810}, "Hold")
advice("no legal undercut", {price=9}, "Review")
advice("14-day floor before DE", {de=1000, median=1200}, "Hold")
advice("recent floor before vendor", {vendor=1000, recent=1200}, "Hold")
advice("14-day floor before vendor close", {vendor=880, median=1200}, "Hold")
advice("price above twice the median", {live=2001}, "Hold")
advice("sudden decline before DE", {de=1000, live=1000, price=1300}, "Hold")
advice("stale scan before DE", {age=3, de=1000}, "Hold")

local function history(name, samples, today, median, days, recent, age)
    local m, n, r, a = A.History(samples, today)
    assert(m == median and n == days and r == recent and a == age,
        ("%s: median=%s days=%s recent=%s age=%s"):format(
            name, tostring(m), tostring(n), tostring(r), tostring(a)))
    count = count + 1
end

history("no history", nil, 100, nil, 0)
history("no scan epoch", {}, nil, nil, 0)
history("today only", {{rawDay=100, minSeen=900}}, 100, 900, 1, 900, 0)
history("last 14 days and duplicate lows", {
    {rawDay=90, minSeen=200}, {rawDay=96, minSeen=1000}, {rawDay=101, minSeen=5000},
    {rawDay="99", minSeen="500"}, {rawDay=99, minSeen=800}, {rawDay=87, minSeen=100},
    {rawDay=86, minSeen=50}, {rawDay=95, minSeen=900},
}, 100, 500, 5, 900, 1)
history("even median rounds up", {
    {rawDay=90, minSeen=200}, {rawDay=96, minSeen=201},
}, 100, 201, 2, 201, 4)
history("unusable samples", {
    {}, {rawDay=99, minSeen="invalid"}, {rawDay=99.5, minSeen=100},
    {rawDay=98, minSeen=-1}, {rawDay=97, minSeen=0}, {rawDay="?", minSeen=100},
}, 100, nil, 0)
history("non-table records", {false, 1010, "bad", {rawDay=98, minSeen=600}},
    100, 600, 1, 600, 2)

print(("Dak Auto List pricing: %d cases passed"):format(count))
