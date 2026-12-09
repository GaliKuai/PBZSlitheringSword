-- Production output: one startup marker and actionable failure diagnostics.
local M={}
function M.new(write)
    local pursuitEvents=0
    return function(message)
        message=tostring(message)
        local lower=message:lower()
        local failure=lower:find('failed',1,true) or lower:find('failure',1,true)
            or lower:find('error',1,true) or lower:find('unavailable',1,true)
            or lower:find('unresolved',1,true) or lower:find('unconfirmed',1,true)
            or lower:find('differs',1,true) or lower:find('mismatch',1,true)
            or lower:find('missing',1,true) or lower:find('deferred',1,true)
            or lower:find('hook retry',1,true) or lower:find('returned no positive',1,true)
            or message:find('RED activation rejected',1,true)
            or message:find('RED input rejected',1,true)
            or message:find('WINDOW pursuit rejected',1,true)
            or message:find('WINDOW pursuit handoff rejected',1,true)
        local pursuitEvent=message:match('^PURSUIT RESOURCE ')
            or message:match('^WINDOW pursuit event=')
            or message:match('^WINDOW paid on pursuit input')
            or message:match('^QTE original input accepted')
        local showPursuit=pursuitEvent and pursuitEvents<24
        if showPursuit then pursuitEvents=pursuitEvents+1 end
        if message:match(' loaded$') or message:match('^LT BLUE TRACE ') or message:match('^PURSUIT DEBIT ') or message:match('^PURSUIT COST ') or showPursuit or failure then
            write('[PBZSlitheringSword] '..message..'\n')
        end
    end
end
return M
