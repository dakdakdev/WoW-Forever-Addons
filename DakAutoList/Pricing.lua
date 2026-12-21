-- All prices are integer copper per unit. Deposits, gains and proceeds are per auction.
local _, A = ...
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local function number(n, lo, hi)
    return type(n) == "number" and n >= lo and n <= hi and n == floor(n)
end
local function money(n) return number(n, 0, 100000000000) end
local function price(n) return money(n) and n > 0 end

function A.Money(c)
    if not money(c) then return "-" end
    local g, s, k = floor(c / 10000), floor(c / 100) % 100, c % 100
    if g > 0 then return ("%dg%02ds%02dc"):format(g,s,k) end
    if s > 0 then return ("%ds%02dc"):format(s,k) end
    return k.."c"
end

local function median(values)
    table.sort(values)
    local n = #values
    if n > 0 then return ceil((values[floor((n+1)/2)] + values[ceil((n+1)/2)]) / 2) end
end

-- Treat multiple scans on a day as a single observation. Reject future and expired dates.
function A.History(history, today)
    local byDay, values, recent = {}, {}, {}
    if type(history) ~= "table" or not number(today,0,1000000) then return nil,0 end
    for _, sample in ipairs(history) do
        if type(sample) ~= "table" then sample = {} end
        local day = tonumber(sample.rawDay)
        local amount = tonumber(sample.minSeen)
        if number(day,today-13,today) and price(amount) then
            byDay[day] = min(byDay[day] or amount,amount)
        end
    end
    local latest
    for d = today,today-13,-1 do
        if byDay[d] then
            latest = latest or d
            values[#values+1] = byDay[d]
            if #recent < 3 then recent[#recent+1] = byDay[d] end
        end
    end
    return median(values), #values, median(recent), latest and today-latest
end

function A.Precheck(r,c)
    if r.block then return r.block end
    if not number(r.qty,1,100000) then return "Nothing above keep count" end
    if not money(r.vendor) then return "Waiting for vendor price" end
    if not money(r.cost) then return "Set unit cost" end
    if c.strict and r.cost == 0 then return "Cost required by rules" end
    if r.deUnknown then return "DE value unknown" end
    if r.de~=nil and not money(r.de) then return "Invalid DE value" end
    if not price(r.price) then return "No Auctionator price" end
    if not number(r.age,0,2) then return "Scan is over 2 days old" end
    if not price(r.median) or not number(r.days,3,14) then return "Need 3 scan days in 14" end
    if not money(r.dep) then return "Deposit unavailable" end
    if not money(c.money) or not money(c.reserve) or c.money < c.reserve + r.dep then
        return "Deposit breaks cash reserve"
    end
end

-- The preview and the vendor comparison must use the same legal tick and stack fee.
local function sale(low, tick, qty, c)
    -- Clamp to legal ticks INSIDE the 5–10% interval, never beyond it.
    local lo, hi = ceil(low*90/(100*tick)), floor(low*95/(100*tick))
    if lo > hi then return nil,"No valid 5-10% price" end
    local ideal = floor(low*(100-c.discount)/(100*tick)+0.5)
    local unit = max(lo,min(hi,ideal))*tick
    local gross = unit*qty
    if not price(gross) then return nil,"Value out of range" end
    return {unit=unit, gross=gross, net=gross-floor(gross*c.cut/100)}
end

-- The disenchant model supplies a mean quantity. Interpolate between the
-- neighbouring whole lots so each outcome pays its own rounded auction cut.
function A.MaterialNet(low,tick,units,c)
    if not price(low) or (tick~=1 and tick~=100) or not number(c.discount,5,10)
       or (c.cut~=5 and c.cut~=15) or type(units)~="number" or units<1 or units>100 then return end
    local n = floor(units)
    local first = sale(low,tick,n,c)
    if not first then return end
    if units==n then return first.net/n end
    local second = sale(low,tick,n+1,c)
    if second then return (first.net+(units-n)*(second.net-first.net))/units end
end

-- Compare the two payouts even when the profit or history checks hold the item.
-- The deposit is refunded on a successful sale. Acquisition cost affects both options.
function A.VendorComparison(r, c, tick)
    if not number(r.qty,1,100000) or not money(r.vendor) then return end
    local vendor = r.vendor*r.qty
    if not money(vendor) then return end
    local q = r.quote
    if not q then
        local low = r.live or r.price
        if not price(low) or (tick ~= 1 and tick ~= 100) or
           not number(c.discount,5,10) or (c.cut ~= 5 and c.cut ~= 15) then return end
        q = sale(low,tick,r.qty,c)
    end
    if not q or not price(q.net) then return end
    local delta = vendor*100 - q.net*95
    local strength
    if delta >= 0 then strength = min(1,delta/(q.net*5)) end
    return {vendor=vendor,net=q.net,unit=q.unit,strength=strength}
end

local function invalidRules(c)
    if not number(c.discount,5,10) or (c.cut ~= 5 and c.cut ~= 15)
       or not number(c.margin,0,999) or not number(c.floor,50,100) or not money(c.minGain) then
        return "Check pricing rules"
    end
end

-- Return the hold reason and, only when the market is credible, a better option.
local function evaluate(r,q,low,c)
    local unit,net = q.unit,q.net
    if low > 2*r.median then return "Price above 2x median","Hold" end
    if unit*100 < r.median*c.floor then return "Below 14-day floor","Hold" end
    if price(r.recent) and unit*100 < r.recent*c.floor then return "Below recent floor","Hold" end
    if unit*4 < r.price*3 then return "Sharp drop since scan","Hold" end
    local vendor,de,cost = r.vendor*r.qty,(r.de or 0)*r.qty,r.cost*r.qty
    local basis = max(cost,vendor,de)
    if cost>max(vendor,de) and net<=cost then return "Below unit cost" end
    if vendor>=max(net,de) then return "Vendor pays as much","Vendor" end
    if de>=net then
        if max(net,vendor)*100>=de*95 then return "DE too close to call","Review" end
        return "DE average is higher","Disenchant"
    end
    -- A successful auction returns its deposit. Budget one failed listing as a safety buffer.
    local gain = net - basis - r.dep
    if gain < max(1,c.minGain) then return "Gain too small after deposit" end
    if gain*100 < basis*c.margin then return "Below minimum margin" end
    q.gain,q.basis,q.low = gain,basis,low
    q.dep,q.qty,q.cut,q.duration,q.de = r.dep,r.qty,c.cut,c.duration,r.de
end

-- An estimate can guide selection, but only a full live book can approve a post.
function A.Advice(r,comparison,c)
    local hold = r.hold or A.Precheck(r,c) or invalidRules(c)
    if hold then return "Hold",hold end
    if not comparison then return "Review","No valid estimate" end
    local reason,choice = evaluate(r,comparison,r.live or r.price,c)
    if choice then return choice,reason end
    if comparison.strength and (r.de or 0)<=r.vendor and r.cost<=r.vendor then
        return "Vendor close",reason or "Vendor within 5% of AH net"
    end
    if reason then return "Hold",reason end
    return "AH"
end

function A.Quote(r, m, c)
    local hold = A.Precheck(r,c) or invalidRules(c)
    if hold then return nil,hold end
    if not m or not price(m.low) or not number(m.depth,1,1000000000) then return nil,"No live buyouts" end
    if m.own ~= false then return nil,"Your listing is active" end
    if m.tick ~= 1 and m.tick ~= 100 then return nil,"Unknown price increment" end
    if m.second and (not price(m.second) or m.second <= m.low) then return nil,"Invalid live prices" end
    if m.depth == 1 and m.second and m.low*4 < m.second*3 then return nil,"One suspicious low unit" end
    local q,reason = sale(m.low,m.tick,r.qty,c)
    if not q then return nil,reason end
    hold = evaluate(r,q,m.low,c)
    if hold then return nil,hold end
    return q
end
