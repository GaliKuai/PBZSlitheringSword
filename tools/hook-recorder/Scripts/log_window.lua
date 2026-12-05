local M={}
local limit=256*1024

local function openRead(path)
    return io.open(path,'rb')
end

function M.position(path)
    local file=openRead(path)
    if not file then return nil end
    local offset=file:seek('end')
    local anchor
    if offset and offset>0 then
        file:seek('set',math.max(0,offset-64))
        anchor=file:read(math.min(offset,64))
    end
    file:close()
    if offset then return {offset=offset,anchor=anchor} end
end

function M.write(path,data)
    local file,message=io.open(path,'wb')
    assert(file,message)
    local wrote,writeError=file:write(data)
    local closed,closeError=file:close()
    assert(wrote,writeError)
    assert(closed,closeError)
end

function M.copyWindow(path,first,last,output)
    if not first then return 'unavailable_at_start',0 end
    if not last then return 'unavailable_at_stop',0 end
    if last.offset<first.offset then return 'reset_during_capture',0 end
    local file=openRead(path)
    if not file then return 'unavailable_at_export',0 end
    local function matches(point)
        if point.offset==0 then return true end
        file:seek('set',math.max(0,point.offset-64))
        return point.anchor~=nil and file:read(math.min(point.offset,64))==point.anchor
    end
    if not matches(first) or not matches(last) then
        file:close()
        return 'log_changed_during_capture_or_export',0
    end
    local length=last.offset-first.offset
    file:seek('set',first.offset)
    local data=file:read(math.min(length,limit)) or ''
    file:close()
    M.write(output,data)
    if #data<math.min(length,limit) then return 'short_read',#data end
    return length>limit and 'truncated_at_256_KiB' or 'complete_visible_bytes',#data
end

function M.line(...)
    local parts={}
    for i=1,select('#',...) do
        local value=select(i,...)
        parts[i]=value==nil and '' or tostring(value):gsub('[\t\r\n]',' ')
    end
    return table.concat(parts,'\t')..'\n'
end

return M
