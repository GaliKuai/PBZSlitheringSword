-- Production output: one startup marker and actionable failure diagnostics.
local M={}
function M.new(write)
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
            or message:find('PURSUIT completed pair recorded',1,true)
            or message:find('PURSUIT stale pair matched',1,true)
            or message:find('PURSUIT native start',1,true)
            or message:find('PURSUIT native end',1,true)
            or message:find('PURSUIT pair snapshot',1,true)
        if message:match(' loaded$') or failure then
            write('[PBZSlitheringSword] '..message..'\n')
        end
    end
end
return M
