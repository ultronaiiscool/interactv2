_G.__NC_FLY_FIXTURE=true
local c=assert(loadfile('fly.luau'))()
_G.__NC_FLY_FIXTURE=nil
local n=0
local function check(v,msg) assert(v,msg); n=n+1 end
check(c.speed(-20)==4,'minimum speed')
check(c.speed(200)==120,'maximum speed')
check(c.speed(26)==26,'normal speed')
check(c.axis(true,false)==1,'up')
check(c.axis(false,true)==-1,'down')
check(c.axis(true,true)==0,'opposed touch cancellation')
check(c.axis(false,false)==0,'hover axis')
check(c.blend(-1)==0,'negative dt')
check(c.blend(0)==0,'zero dt')
check(c.blend(10)==c.blend(.1),'long frame clamp')
check(c.blend(.016)>0 and c.blend(.016)<1,'smoothing bounded')
local hits=0
c.disconnect({{Disconnect=function() hits=hits+1 end},{Disconnect=function() error('fixture disconnect failure') end},{Disconnect=function() hits=hits+1 end}})
check(hits==2,'cleanup continues past disconnect failure')
local b={total=0,items={}}; for i=1,5 do c.push(b,i,3) end
local items=c.ordered(b,3)
check(#items==3 and items[1]==3 and items[3]==5,'bounded chronological report buffer')
print('PASS '..n..' flight helper assertions; GUI and physics require device testing')
