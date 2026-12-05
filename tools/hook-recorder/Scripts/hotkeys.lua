local M={}
local modifierNames={CTRL='CONTROL',CONTROL='CONTROL',ALT='ALT',SHIFT='SHIFT'}
local modifierOrder={'CONTROL','ALT','SHIFT'}
local modifierLabels={CONTROL='Ctrl',ALT='Alt',SHIFT='Shift'}
local aliases={['0']='ZERO',['1']='ONE',['2']='TWO',['3']='THREE',['4']='FOUR',
    ['5']='FIVE',['6']='SIX',['7']='SEVEN',['8']='EIGHT',['9']='NINE',ENTER='RETURN',ESC='ESCAPE'}
local function trim(text) return text:match('^%s*(.-)%s*$') end

function M.parse(text,keys,modifiers)
    local primary,display
    local used={}
    for part in (text..'+'):gmatch('(.-)%+') do
        local token=trim(part):upper()
        local modifier=modifierNames[token]
        if modifier then
            assert(not used[modifier],'duplicate modifier '..token)
            used[modifier]=true
        else
            local name=aliases[token] or token
            assert(not primary and type(keys[name])=='number','invalid or multiple primary keys in '..text)
            primary=keys[name];display=token
        end
    end
    assert(primary,'missing primary key in '..text)
    local codes,names={},{}
    local id=tostring(primary)
    for _,name in ipairs(modifierOrder) do
        if used[name] then
            codes[#codes+1]=assert(modifiers[name],'missing UE4SS modifier '..name)
            names[#names+1]=modifierLabels[name]
            id=id..':'..name
        end
    end
    names[#names+1]=display
    return {key=primary,modifiers=codes,label=table.concat(names,'+'),id=id}
end

function M.load(path,keys,modifiers)
    local file,message=io.open(path,'rb')
    assert(file,message)
    local text=file:read(4097) or ''
    file:close()
    assert(#text<=4096,'hotkeys.ini exceeds 4096 bytes')
    text=text:gsub('^\239\187\191','')
    local bindings={}
    for line in text:gmatch('[^\r\n]+') do
        local body=trim(line:gsub('[;#].*$',''))
        if body~='' then
            local name,value=body:match('^(%a+)%s*=%s*(.+)$')
            name=name and name:lower()
            assert(name=='start' or name=='stop','expected Start= or Stop= in hotkeys.ini')
            assert(not bindings[name],'duplicate '..name..' in hotkeys.ini')
            bindings[name]=M.parse(value,keys,modifiers)
        end
    end
    assert(bindings.start and bindings.stop,'hotkeys.ini requires both Start and Stop')
    return bindings
end

return M
