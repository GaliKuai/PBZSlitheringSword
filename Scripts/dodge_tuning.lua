-- Only two motion values are live; combat/config/UI modules stay independent.
local M={}
local LIMIT=1024
local function read(path)
    local file=io.open(path,'rb')
    if not file then return end
    local ok,text=pcall(file.read,file,LIMIT+1)
    file:close()
    assert(ok,'dodge tuning read failed')
    return text
end
function M.new(path,log,reader)
    local self={speed=100,returnSpeed=100}
    function self:update(now)
        if self.checkedAt and now>=self.checkedAt and now-self.checkedAt<1 then return end
        self.checkedAt=now
        local ok,text=pcall(reader or read,path)
        if ok and text==self.lastText then self.lastError=nil;return end
        local parsed,values=pcall(function()
            assert(ok,'dodge tuning read failed')
            local nextValues={DodgeSpeed=100,ReturnSpeed=100}
            if text==nil then return nextValues end
            assert(type(text)=='string'and #text<=LIMIT,'dodge tuning exceeds 1 KiB')
            local seen={}
            for line in (text:gsub('^\239\187\191','')..'\n'):gmatch('([^\r\n]*)[\r\n]')do
                line=line:gsub('[;#].*$',''):match('^%s*(.-)%s*$')
                if line~=''then
                    local key,value=line:match('^(%w+)%s*=%s*(.-)%s*$')
                    assert(key,'invalid dodge tuning setting')
                    if nextValues[key]then
                        local n=tonumber(value)
                        assert(not seen[key]and n and n==n and n>=50 and n<=200 and n%1==0,
                            'invalid dodge tuning value: '..key)
                        seen[key]=true;nextValues[key]=n
                    end
                end
            end
            return nextValues
        end)
        if not parsed then
            if self.lastError~=tostring(values)then log('DODGE tuning failed: '..tostring(values));self.lastError=tostring(values)end
            return
        end
        self.speed=values.DodgeSpeed;self.returnSpeed=values.ReturnSpeed
        self.lastText=text;self.lastError=nil
    end
    function self:snapshot()
        return {speed=self.speed,returnSpeed=self.returnSpeed,
            slow=.7*self.speed/100,blendOut=.18/.7*100/self.returnSpeed}
    end
    return self
end
return M
