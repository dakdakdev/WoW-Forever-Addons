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
        assert(q.gain == q.net - math.max(input.cost, input.vendor) * input.qty - input.dep,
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
