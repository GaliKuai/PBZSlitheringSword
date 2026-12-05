return function(Q)
    local rows,count={},0
    local function eq(a,b)count=count+1;assert(a==b,tostring(a)..' ~= '..tostring(b))end
    local function test(name,fn)local ok,err=pcall(fn);rows[#rows+1]={name=name,passed=ok,error=not ok and tostring(err)or nil}end
    local INPUT='/PBZInput/InputActions/IA_Execution.IA_Execution'
    local CAN='/SGameExecution/GA/GA_PerformExecutionBase.GA_PerformExecutionBase_C:K2_CanActivateAbility'
    local EVENT='/Script/SGameInputSystem.AbilityInputUtils:TryActivateAbilitiesByTagAndInput'
    local SELECTOR='/PBZCombatAsset/Prototypes/Abilities/GA_PerformShachiWeaponExecution.GA_PerformShachiWeaponExecution_C'
    local function setup()
        local serial=0
        local function object(path,fields)
            serial=serial+1;local address=serial;local o=fields or{}
            o.path=path;o.IsValid=function()return true end;o.GetAddress=function()return address end;return o
        end
        local pawn=object('Player');local asc=object('ASC');local input=object(INPUT);local target=object('Enemy')
        local c={pawn=pawn,asc=asc,scope='world',now=1,alive=true}
        local flags={down=false,paused=false,target=true,shown=true}
        local core={energy=200,window={target=target,untilTime=2}}
        local window={core=core,armed=true,scope=c.scope,choices=0}
        local n={context=function()return c end,pursuit={},log=function()end,
            valid=function(o)return type(o)=='table'and type(o.IsValid)=='function'and o:IsValid()end,
            path=function(o)return o and o.path end,object=function(o)return o end,
            ref=function(o)return {object=o}end,resolve=function(r)return r and(r.object or r)end,
            validTarget=function()return flags.target end}
        local component=object('Input',{IsHolding=function(_,action)eq(action,input);return flags.down end})
        local lib=object('InputLib',{GetSGameInputComponent=function(_,actor)eq(actor,pawn);return component end})
        local game=object('Gameplay',{IsGamePaused=function()return flags.paused end})
        n.find=function(path)
            if path==INPUT then return input end
            if path=='/Script/SGameInputSystem.Default__SGameInputUtils'then return lib end
            if path=='/Script/Engine.Default__GameplayStatics'then return game end
            return object(path,{GetFunctionFlags=function()return path==EVENT and 0x400 or 0 end})
        end
        local ui={removals=0,updates=0,remove=function(self)self.removals=self.removals+1 end,
            update=function(self)self.updates=self.updates+1;return flags.shown end}
        window.choose=function(self,context)
            eq(context,c);self.choices=self.choices+1;self.core.selection={};n.pursuit.pending={};return true
        end
        local hooks={}
        RegisterHook=function(path,pre,post)hooks[path]={pre=pre,post=post};return 1,2 end
        local q=Q.new(n,window,ui)
        local klass=object(SELECTOR)
        local ability=object('Selector',{GetClass=function()return klass end,GetAvatarActorFromActorInfo=function()return pawn end})
        return q,n,window,ui,c,flags,hooks,input,ability,klass,object
    end
    test('原生InputAction事件选择一次，同键处决选择器受控，执行本身不阻断',function()
        local q,n,w,ui,c,f,h,input,a,klass=setup();q:update(c);eq(q.visible,true)
        eq(h[CAN].pre(a),false)
        h[EVENT].pre({},c.asc,input);eq(w.choices,1);eq(w.core.energy,200);eq(q.visible,false)
        h[EVENT].pre({},c.asc,input);eq(w.choices,1)
        eq(h[CAN].pre(a),false)
        klass.path='GA_TieKuangQuanTao_Execution_02_C';eq(h[CAN].pre(a),nil)
    end)
    test('已按住追击键不自动选，必须松开后重新点按',function()
        local q,n,w,ui,c,f=setup();f.down=true;q:update(c);q:update(c);eq(w.choices,0)
        f.down=false;q:update(c);f.down=true;q:update(c);eq(w.choices,1)
        q:update(c);eq(w.choices,1)
    end)
    test('其他输入、其他玩家和隐藏QTE不选择',function()
        local q,n,w,ui,c,f,h,input,a,klass,obj=setup();q:update(c)
        h[EVENT].pre({},obj('ForeignASC'),input);h[EVENT].pre({},c.asc,obj('IA_Attack'));eq(w.choices,0)
        f.shown=false;q:update(c);h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(h[CAN].pre(a),nil)
    end)
    test('窗口超时或目标失效不追击不扣费，输入恢复原生处理',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c);c.now=2;q:update(c)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(w.core.energy,200);eq(h[CAN].pre(a),nil)
        c.now=1;f.target=false;q:update(c);eq(q.visible,false);eq(w.choices,0)
    end)
    test('暂停和换世界关闭QTE，不把旧窗口带给新玩家',function()
        local q,n,w,ui,c,f,h,input=setup();q:update(c);f.paused=true;q:update(c)
        h[EVENT].pre({},c.asc,input);eq(w.choices,0);eq(q.visible,false)
        f.paused=false;c.scope='new world';q:update(c);eq(q.visible,false);eq(w.choices,0)
    end)
    test('UI故障取消未选窗口，保留全部势能与其他原生技能',function()
        local q,n,w,ui,c,f,h,input,a=setup();q:update(c);q:fail(c,'fixture UI failure')
        eq(w.core.window,nil);eq(w.core.energy,200);eq(q.visible,false)
        eq(h[CAN].pre(a),nil);h[EVENT].pre({},c.asc,input);eq(w.choices,0)
    end)
    test('预览五秒不拦输入，不选择、不扣费，到期自动移除',function()
        local q,n,w,ui,c,f,h=setup();w.core.window=nil;w.armed=false
        q:preview(c);eq(q.previewWindow.untilTime,6);eq(q.visible,false);eq(w.choices,0);eq(w.core.energy,200)
        eq(next(h),nil);c.now=6;q:update(c);eq(q.previewWindow,nil);eq(n.pursuit.pending,nil)
    end)
    return rows,count
end
