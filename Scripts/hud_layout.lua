-- Presentation settings shared with Mods Menu. Only this small file is re-read.
local M={}
local LIMIT=4096
local fields={OffsetX={-2000,4000},OffsetY={-2000,4000},Slant={-65,0}}
local function read(path)
    local file=io.open(path,'rb')
    if not file then return end
    local ok,text=pcall(file.read,file,LIMIT+1)
    file:close()
    assert(ok,'HUD layout file read failed')
    return text
end
function M.new(cfg,path,log,reader)
    local defaults={OffsetX=cfg.hudOffsetX,OffsetY=cfg.hudOffsetY,Slant=-45}
    local layout={values=defaults}
    function layout:update(now)
        if self.checkedAt and now>=self.checkedAt and now-self.checkedAt<1 then return end
        self.checkedAt=now
        local ok,text=pcall(reader or read,path)
        if ok and text==self.lastText then return end
        local parsed,values=pcall(function()
            assert(ok,'HUD layout file read failed')
            if text==nil then return defaults end
            assert(type(text)=='string' and #text<=LIMIT,'HUD layout file exceeds 4 KiB')
            local nextValues={OffsetX=defaults.OffsetX,OffsetY=defaults.OffsetY,Slant=defaults.Slant}
            local seen={}
            for line in (text:gsub('^\239\187\191','')..'\n'):gmatch('([^\r\n]*)[\r\n]')do
                line=line:gsub('[;#].*$',''):match('^%s*(.-)%s*$')
                if line~='' then
                    local key,value=line:match('^(%w+)%s*=%s*(.-)%s*$')
                    assert(key,'invalid HUD layout setting')
                    if fields[key]then
                        local number=tonumber(value)
                        assert(not seen[key] and number and number==number and number>=fields[key][1]
                            and number<=fields[key][2],'invalid HUD layout value for '..key)
                        seen[key]=true;nextValues[key]=number
                    end
                end
            end
            return nextValues
        end)
        if not parsed then
            if self.lastError~=tostring(values)then log('HUD layout failed: '..tostring(values));self.lastError=tostring(values)end
            return
        end
        self.lastText=text;self.lastError=nil;self.values=values
    end
    return layout
end
return M
