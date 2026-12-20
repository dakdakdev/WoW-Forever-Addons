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
    if not price(r.price) then return "No Auctionator price" end
    if not number(r.age,0,2) then return "Scan is over 2 days old" end
    if not price(r.median) or not number(r.days,3,14) then return "Need 3 scan days in 14" end
    if not money(r.dep) then return "Deposit unavailable" end
    if not money(c.money) or not money(c.reserve) or c.money < c.reserve + r.dep then
        return "Deposit breaks cash reserve"
    end
end

function A.Quote(r, m, c)
    local hold = A.Precheck(r,c)
    if hold then return nil,hold end
    if not number(c.discount,5,10) or (c.cut ~= 5 and c.cut ~= 15)
       or not number(c.margin,0,999) or not number(c.floor,50,100) or not money(c.minGain) then
        return nil,"Check pricing rules"
    end
    if not m or not price(m.low) or not number(m.depth,1,1000000000) then return nil,"No live buyouts" end
    if m.own ~= false then return nil,"Your listing is active" end
    if m.tick ~= 1 and m.tick ~= 100 then return nil,"Unknown price increment" end
    if m.second and (not price(m.second) or m.second <= m.low) then return nil,"Invalid live prices" end
    if m.depth == 1 and m.second and m.low*4 < m.second*3 then return nil,"One suspicious low unit" end
    if m.low > 2*r.median then return nil,"Live price above 2x median" end

    -- Clamp to legal ticks INSIDE the 5–10% interval, never beyond it.
    local tick = m.tick
    local lo, hi = ceil(m.low*90/(100*tick)), floor(m.low*95/(100*tick))
    if lo > hi then return nil,"No valid 5-10% price" end
    local ideal = floor(m.low*(100-c.discount)/(100*tick)+0.5)
    local unit = max(lo,min(hi,ideal))*tick
    if unit*100 < r.median*c.floor then return nil,"Below 14-day floor" end
    if price(r.recent) and unit*100 < r.recent*c.floor then return nil,"Below recent floor" end
    if unit*4 < r.price*3 then return nil,"Sharp drop since scan" end
    local gross = unit*r.qty
    if not price(gross) then return nil,"Value out of range" end
    local net = gross - floor(gross*c.cut/100)
    local basis = max(r.cost,r.vendor)*r.qty
    if net <= basis then return nil,r.cost > r.vendor and "Below unit cost" or "Vendor pays as much" end
    -- A successful auction returns its deposit. Budget one failed listing as a safety buffer.
    local gain = net - basis - r.dep
    if gain < max(1,c.minGain) then return nil,"Gain too small after deposit" end
    if gain*100 < basis*c.margin then return nil,"Below minimum margin" end
    return {unit=unit,gross=gross,net=net,gain=gain,basis=basis,low=m.low,
            dep=r.dep,qty=r.qty,cut=c.cut,duration=c.duration}
end
