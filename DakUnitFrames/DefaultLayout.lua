local _, addon = ...
local baseline = {
 player={position={-310,-175},size={280,130,15}},
 target={position={70,-175},size={280,130,15}},
 targettarget={position={380,-175},size={140,90}},
}

local function round(value)
 return math.floor(value+.5)
end

function addon.GetDefaultLayout(unit)
 local layout=baseline[unit]
 local w,h=UIParent:GetSize()
 -- Work in UI coordinates, which incorporate both resolution and UI scale.
 -- Keep the familiar size on wider screens and shrink the layout as space runs out.
 local scale=math.min(1,w/1366,h/768)
 if scale<=0 then scale=1 end
 local size,position=layout.size,layout.position
 return {
  round(size[1]*scale),round(size[2]*scale),size[3] and round(size[3]*scale),
 }, {
  round(position[1]*scale),round(position[2]*scale),
 }
end
