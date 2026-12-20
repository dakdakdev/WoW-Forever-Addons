local addonName, addon = ...
local family = 'Interface\\AddOns\\'..addonName..'\\Media\\LiberationSans-Bold.ttf'
local fallback = 'Fonts\\ARIALN.TTF'
-- Liberation Sans and Arial Narrow lack the glyphs these clients use.
local locale = GetLocale and GetLocale()
addon.UseClientFont = locale=='koKR' or locale=='zhCN' or locale=='zhTW'
if addon.UseClientFont then
 family = STANDARD_TEXT_FONT or UNIT_NAME_FONT or family
 fallback = UNIT_NAME_FONT or family
end
local outline = 'OUTLINE'
local shadowAlpha = .9
local native = setmetatable({}, {__mode='k'})
local buttonFonts, count = {}, 0

local function supportsFont(region)
 local kind=type(region)
 return (kind=='table' or kind=='userdata') and region.GetFont and region.SetFont
  and not (region.IsForbidden and region:IsForbidden())
end

local function readFont(region)
 local file,size,flags=region:GetFont()
 if type(size)=='number' and size>0 then return file,size,flags end
end

function addon.SetUIFont(region,size,unitFace,nativeFace)
 if not supportsFont(region) then return end
 local file,current,flags=readFont(region)
 local font=nativeFace or (unitFace and fallback or family)
 size=size or current or 12
 if file~=font or current~=size or flags~=outline then
  if region:SetFont(font,size,outline)==false and font~=fallback then region:SetFont(fallback,size,outline) end
 end
 if region.SetShadowColor then region:SetShadowColor(0,0,0,shadowAlpha) end
 if region.SetShadowOffset then region:SetShadowOffset(1,-1) end
end

function addon.NewUIFontString(parent,layer,template,size,unitFace)
 local region=parent:CreateFontString(nil,layer,template)
 addon.SetUIFont(region,size,unitFace)
 return region
end

local function shadow(region)
 local color=region.GetShadowColor and {region:GetShadowColor()}
 local offset=region.GetShadowOffset and {region:GetShadowOffset()}
 if color and #color~=4 then color=nil end
 if offset and #offset~=2 then offset=nil end
 return color,offset
end

local function sameShadowColor(color)
 return color and color[1]==0 and color[2]==0 and color[3]==0 and math.abs(color[4]-shadowAlpha)<.01
end

local function sameShadowOffset(offset)
 return offset and offset[1]==1 and offset[2]==-1
end

function addon.ApplyNativeUIFont(region,enabled,size,preserveStyle)
 if not supportsFont(region) then return end
 local original=native[region]
 if not enabled and not original then return end
 local file,current,flags=readFont(region)
 local color,offset
 if not preserveStyle then color,offset=shadow(region) end
 if enabled then
  if not file then return end
  if not original then
   original={file=file,size=current,flags=flags,color=color,offset=offset}
   native[region]=original
  else
   if file~=original.appliedFile then original.file=file end
   if current~=original.appliedSize then original.size=current end
   if flags~=original.appliedFlags then original.flags=flags end
   if color and not sameShadowColor(color) then original.color=color end
   if offset and not sameShadowOffset(offset) then original.offset=offset end
  end
  if preserveStyle then
   if not addon.UseClientFont and file~=family then region:SetFont(family,current,flags) end
  else
   addon.SetUIFont(region,size or original.size,false,addon.UseClientFont and file)
  end
  original.appliedFile,original.appliedSize,original.appliedFlags=readFont(region)
 else
  if file then
   local fontFile=file==original.appliedFile and original.file or file
   local fontSize=current==original.appliedSize and original.size or current
   local fontFlags=flags
   if flags==original.appliedFlags then fontFlags=original.flags end
   if fontFile~=file or fontSize~=current or fontFlags~=flags then region:SetFont(fontFile,fontSize,fontFlags) end
  end
  if original.color and sameShadowColor(color) then
   region:SetShadowColor(unpack(original.color))
  end
  if original.offset and sameShadowOffset(offset) then
   region:SetShadowOffset(unpack(original.offset))
  end
  native[region]=nil
 end
end

local states={{'GetNormalFontObject','SetNormalFontObject'},
 {'GetHighlightFontObject','SetHighlightFontObject'},{'GetDisabledFontObject','SetDisabledFontObject'}}

function addon.StyleUIButton(button)
 if not CreateFont then return end
 for _,state in ipairs(states) do
  local get,set=button[state[1]],button[state[2]]
  local source=get and get(button)
  if supportsFont(source) and set then
   local copy=buttonFonts[source]
   if not copy then
    count=count+1
    copy=CreateFont('DakUIControlFont'..count)
    copy:SetFontObject(source)
    local _,size=readFont(source)
    addon.SetUIFont(copy,size)
    buttonFonts[source]=copy
    buttonFonts[copy]=copy
   end
   set(button,copy)
  end
 end
end
