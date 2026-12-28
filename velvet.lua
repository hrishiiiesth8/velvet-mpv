-- Velvet | a compact streaming-style controller for mpv on Windows
-- All icons and gradients are drawn in the OSD. No assets, font packs or network calls.
local mp = require 'mp'
local utils = require 'mp.utils'
local opts = {click_pause=false, hide_ms=2400, scale=1}
require('mp.options').read_options(opts, 'velvet')
local str,num,flag,native=mp.get_property,mp.get_property_number,mp.get_property_bool,mp.get_property_native
local set=mp.set_property_native
local fmt, floor, min, max, abs = string.format,math.floor,math.min,math.max,math.abs
local function clamp(x,a,b) return max(a,min(b,x)) end
local function round(x) return floor(x+0.5) end
local function now() return mp.get_time() end
local function command(...) return mp.commandv('no-osd',...) end
local function clock(t)
    t=floor(max(t or 0,0))
    if t >= 3600 then return fmt('%d:%02d:%02d',floor(t/3600),floor(t/60)%60,t%60) end
    return fmt('%d:%02d',floor(t/60),t%60)
end
local function clean(t)
    return (t or ''):gsub('[%c]',' '):gsub('^%s+',''):gsub('%s+$','')
end
local function filetitle(s)
    local f=(s or ''):match('[^/\\]+$') or s
    return clean((f or ''):gsub('%.%w%w?%w?%w?%w?%w?$',''):gsub('_',' '))
end
local function title()
    local m=str('media-title','')
    if m=='' or m==str('filename','') or m:find('://',1,true) then return filetitle(str('filename','')) end
    return clean(m)
end
local function fit(text,width,size)
    local used,out=0,{}
    for c in text:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
        local n=c:match('[ ilI1.,:!|]') and .32 or c:match('[A-ZMW@]') and .65 or c:byte()>223 and 1 or .54
        used=used+size*n
        if used>width-size*.72 then return table.concat(out)..'…' end
        out[#out+1]=c
    end
    return text
end
local function escaped(s) return mp.command_native({'escape-ass',tostring(s)}) end
local W,H,sx,sy,mx,my=0,0,1,1,-1,-1
local ui=mp.create_osd_overlay('ass-events')
ui.z=52
local lines,regions={},{}
local alpha=1
local white,red,gray,panel='FFFFFF','1A09EB','C5C2BF','1B1919' -- BGR
local function color(c,a)
    return fmt('\\1c&H%s&\\alpha&H%02X&',c or white,255-round(255*clamp((a or 1)*alpha,0,1)))
end
local function label(x,y,text,size,bold,c,anchor,a)
    lines[#lines+1]=fmt('{\\an%d\\pos(%.2f,%.2f)\\q2\\fnSegoe UI%s\\fs%.2f\\bord0\\shad0\\b%d%s}%s',
        anchor or 5,x,y,bold==600 and ' Semibold' or '',size*(size<13 and 1 or 1.12),bold==true and 1 or 0,color(c,a),escaped(text))
end
local function vector(path,c,a)
    lines[#lines+1]='{\\an7\\pos(0,0)\\bord0\\shad0\\p4'..color(c,a)..'}'..path..'{\\p0}'
end
local function pt(x,y) return round(8*x)..' '..round(8*y)..' ' end
local function box(x,y,w,h,r,c,a)
    if w<=0 or h<=0 then return end
    local X,Y=x+w,y+h
    r=min(r or 0,w*.5,h*.5)
    if r<.2 then
        vector('m '..pt(x,y)..'l '..pt(X,y)..pt(X,Y)..pt(x,Y),c,a)
        return
    end
    local q=r*.44772
    vector('m '..pt(x+r,y)..'l '..pt(X-r,y)..'b '..pt(X-q,y)..pt(X,y+q)..pt(X,y+r)
         ..'l '..pt(X,Y-r)..'b '..pt(X,Y-q)..pt(X-q,Y)..pt(X-r,Y)
         ..'l '..pt(x+r,Y)..'b '..pt(x+q,Y)..pt(x,Y-q)..pt(x,Y-r)
         ..'l '..pt(x,y+r)..'b '..pt(x,y+q)..pt(x+q,y)..pt(x+r,y),c,a)
end
local function dot(x,y,r,c,a) box(x-r,y-r,r*2,r*2,r,c,a) end
local function poly(points,c,a)
    local p={'m ',pt(points[1],points[2]),'l '}
    for i=3,#points,2 do p[#p+1]=pt(points[i],points[i+1]) end
    vector(table.concat(p),c,a)
end
-- A continuous stroked outline with joined corners. Coordinates are in design pixels.
local function stroke(p,t,c,a)
    local l,r={},{}
    local nx,ny
    for i=1,#p,2 do
        local x,y=p[i],p[i+1]
        local ax,ay=nx,ny
        if p[i+2] then
            local dx,dy=p[i+2]-x,p[i+3]-y
            local d=max(.001,math.sqrt(dx*dx+dy*dy))
            nx,ny=-dy/d,dx/d
        end
        ax,ay=ax or nx,ay or ny
        local f=t*.5/max(.4,1+ax*nx+ay*ny)
        local dx,dy=(nx+ax)*f,(ny+ay)*f
        l[#l+1]=pt(x+dx,y+dy)
        r[#r+1]=pt(x-dx,y-dy)
    end
    local v='m '..l[1]..'l '..table.concat(l,'',2)
    for i=#r,1,-1 do v=v..r[i] end
    vector(v,c,a)
end
local function icon(name,x,y,k,c)
    k=k or 1
    local function coords(p)
        for i=1,#p,2 do p[i]=x+p[i]*k;p[i+1]=y+p[i+1]*k end
        return p
    end
    local function line(p,t) stroke(coords(p),(t or 2.25)*k,c) end
    local function fill(p) poly(coords(p),c) end
    local function rect(a,b,w,h,r) box(x+k*a,y+k*b,w*k,h*k,(r or 0)*k,c) end
    local function arc(a,b,r,start,finish,t,dir)
        local p={}
        for i=0,32 do
            local rad=math.rad(start+(finish-start)*i/32)
            p[#p+1]=a+(dir or 1)*r*math.cos(rad)
            p[#p+1]=b+r*math.sin(rad)
        end
        line(p,t)
    end
    if name=='play' then fill({-9,-13,12,0,-9,13})
    elseif name=='pause' then rect(-10,-12,7,24,.9);rect(3,-12,7,24,.9)
    elseif name=='rew' or name=='fwd' then
        local d=name=='rew' and -1 or 1
        arc(0,1,11,-87,-382,2.35,d)
        fill({6*d,-10,-1.5*d,-15.2,-1.5*d,-4.8})
        label(x,y+1.6*k,'10',11.4*k,true,c)
    elseif name=='sound' or name=='quiet' or name=='muted' then
        fill({-13,-4.7,-8,-4.7,-1,-10.7,-1,10.7,-8,4.7,-13,4.7})
        if name=='muted' then line({3,-4.3,12,4.3});line({3,4.3,12,-4.3})
        else arc(-1,0,7,-48,48,2.3); if name=='sound' then arc(-1,0,12.2,-51,51,2.3) end end
    elseif name=='full' or name=='restore' then
        for _,a in ipairs({-1,1}) do for _,b in ipairs({-1,1}) do
            if name=='full' then line({a*4,b*10.5,a*12,b*10.5,a*12,b*3},2.8)
            else line({a*12,b*3.5,a*4.5,b*3.5,a*4.5,b*11},2.8) end
        end end
    elseif name=='tracks' then
        line({-9,-10,10,-10,12,-8,12,6,10,8,1,8,-5,13,-5,8,-10,8,-12,6,-12,-8,-10,-10,-8,-10},2)
        rect(-8,-4,5,1.9,.4);rect(-1,-4,9,1.9,.4);rect(-8,1,10,1.9,.4);rect(4,1,4,1.9,.4)
    elseif name=='rate' then
        arc(0,1,12,143,397,2.2)
        for _,d in ipairs({195,230,270,345}) do
            local v=math.rad(d)
            line({8*math.cos(v),1+8*math.sin(v),10*math.cos(v),1+10*math.sin(v)},1.7)
        end
        fill({-1,0,7,-7,1.7,2.4});rect(-2,0,4,4,2)
        line({-10,8,10,8},2)
    elseif name=='list' then
        for _,dy in ipairs({-8,0,8}) do rect(-12,dy-1.6,3.2,3.2,.7);rect(-5,dy-1.2,17,2.4,.4) end
    elseif name=='next' then fill({-10,-10,6,0,-10,10});rect(6.7,-10,3.5,20,.6)
    elseif name=='back' then line({1,-10,-9,0,1,10},2.4);line({-9,0,12,0},2.4)
    elseif name=='min' then rect(-7,-.7,14,1.4)
    elseif name=='max' then line({-7,-6,7,-6,7,6,-7,6,-7,-6.7},1.5)
    elseif name=='unmax' then line({-8,-3,4,-3,4,7,-8,7,-8,-3.5},1.5);line({-4,-4,-4,-7,8,-7,8,3,5,3},1.5)
    elseif name=='close' then line({-6,-6,6,6},1.8);line({-6,6,6,-6},1.8)
    elseif name=='check' then line({-7,0,-2,5,8,-6},2.4)
    elseif name=='arrow' then line({-2,-5,3,0,-2,5},1.9)
    elseif name=='more' then for i=-1,1 do rect(8*i-2,-2,4,4,2) end
    elseif name=='folder' then line({-11,-8,-3,-8,0,-5,11,-5,11,8,-11,8,-11,-9},2);line({-10,-2,11,-2},2)
    end
end

local render,act,menuData
local menu,drag,pressed,tip,toast
local hidden,remaining,shuffled,dialog=false,false,false,false
local volumeUntil,expires,hoverAt=0,0,0
local hoverId,keyboard,lastSeek=nil,false,0
local markAudio,markSub,zoomIndex,cropIndex=nil,nil,3,1
local chapters,bookmarks={},{}
local trims={top=0,right=0,bottom=0,left=0}
local clip
local function recording() return clip~=nil end
local renderTimer=mp.add_timeout(.016,function() render() end)
local function dirty()
    if not renderTimer:is_enabled() then renderTimer:resume() end
end
local function wake()
    hidden=false
    expires=now()+opts.hide_ms/1000
    dirty()
end
local function notify(s)
    toast={text=s,untilTime=now()+1.15}
    dirty()
end
local function inrect(x,y,w,h) return mx>=x and mx<x+w and my>=y and my<y+h end
local function region(id,x,y,w,h,fn,arg)
    regions[#regions+1]={id=id,x=x,y=y,w=w,h=h,fn=fn,arg=arg}
    return inrect(x,y,w,h)
end
local function hit()
    for i=#regions,1,-1 do
        local p=regions[i]
        if inrect(p.x,p.y,p.w,p.h) then return p end
    end
end
local function openMenu(page,from)
    if not page or (menu and menu.page==page and not from) then menu=nil
    else
        local context=page=='menu'
        menu={page=page,parent=from,first=1,idx=1,initial=true,
              x=context and mx>0 and mx or nil,y=context and my>0 and my or nil}
    end
    volumeUntil=0
    keyboard=false
    wake()
end
local function trackname(t)
    local language={eng='English',hin='Hindi',jpn='Japanese',fra='French',fre='French',deu='German',ger='German',spa='Spanish',ita='Italian',por='Portuguese',kor='Korean',zho='Chinese',chi='Chinese',tam='Tamil',tel='Telugu',mar='Marathi',ben='Bengali',rus='Russian',ara='Arabic',mal='Malayalam',kan='Kannada',en='English',hi='Hindi',ja='Japanese'}
    local lang=language[t.lang] or (t.lang and t.lang~='und' and t.lang:upper() or '')
    local name=clean(t.title or '')
    if name=='' and t.external then name=filetitle(t['external-filename']) end
    if lang~='' and not name:lower():find(lang:lower(),1,true) then name=lang..(name~='' and ' · '..name or '') end
    return name~='' and name or ('Track '..tostring(t.id))
end
local function selectTrack(kind,id)
    local prop=kind=='sub' and 'sid' or 'aid'
    set(prop,id or 'no')
    if kind=='sub' and id then set('sub-visibility',true) end
    local name='Off'
    for _,t in ipairs(native('track-list',{})) do
        if t.type==kind and t.id==id then name=trackname(t) end
    end
    notify((kind=='sub' and 'Subtitles' or 'Audio')..'  ·  '..name)
end
local function cycleTrack(kind,dir)
    local tracks=kind=='sub' and {false} or {}
    local n=kind=='sub' and 1 or 0
    for _,t in ipairs(native('track-list',{})) do
        if t.type==kind then
            tracks[#tracks+1]=t.id
            if t.selected then n=#tracks end
        end
    end
    if #tracks<=(kind=='sub' and 1 or 0) then notify(kind=='sub' and 'No subtitles' or 'No audio tracks');return end
    selectTrack(kind,tracks[(n+dir-1)%#tracks+1])
end
local function jump(delta)
    if not flag('seekable',false) then notify('Seeking unavailable');return end
    command('seek',delta,'relative+exact')
    local n=round(abs(delta)*10)/10
    notify((delta<0 and '−' or '+')..(n>=60 and n%60==0 and (n/60)..' min' or n..' s'))
    wake()
end
local function volume(delta,absolute)
    local n=clamp((absolute and 0 or num('volume',100))+delta,0,num('volume-max',125))
    set('volume',n)
    if n>0 then set('mute',false) end
    notify('Volume  '..round(n)..'%')
end
local function speed(v)
    v=clamp(round(v*100)/100,.1,32)
    set('speed',v)
    notify('Playback speed  '..v..'×')
end
local function delayBy(prop,dt)
    local v=round((num(prop,0)+dt)*1000)
    set(prop,v/1000)
    if not menu then notify((prop=='sub-delay' and 'Subtitle' or 'Audio')..fmt(' delay  %+d ms',v)) end
end
local function chooseFile(sub)
    if dialog then return end
    dialog=true
    local ps=[[
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName System.Windows.Forms
$d = New-Object System.Windows.Forms.OpenFileDialog
$d.RestoreDirectory = $true
]]..(sub and [[
$d.Title = 'Add subtitles'
$d.Filter = 'Subtitles|*.srt;*.ass;*.ssa;*.vtt;*.sub;*.idx;*.sup;*.ttml|All files|*.*'
]] or [[
$d.Title = 'Open media'
$d.Multiselect = $true
$d.Filter = 'Media files|*.mkv;*.mp4;*.webm;*.avi;*.mov;*.m4v;*.mpg;*.mpeg;*.ts;*.m2ts;*.flv;*.wmv;*.3gp;*.ogv;*.mp3;*.wav;*.flac;*.m4a;*.aac;*.ogg;*.opus;*.m3u;*.m3u8;*.pls|All files|*.*'
]])..[[
$w = New-Object System.Windows.Forms.Form
$w.ShowInTaskbar = $false
$w.TopMost = $true
$w.Opacity = 0
$w.Show()
if ($d.ShowDialog($w) -eq 'OK') { $d.FileNames | ForEach-Object { [Console]::WriteLine($_) } }
$w.Dispose()
$d.Dispose()
]]
    mp.command_native_async({name='subprocess',playback_only=false,capture_stdout=true,capture_stderr=true,
        args={utils.join_path(os.getenv('SystemRoot') or [[C:\Windows]],[[System32\WindowsPowerShell\v1.0\powershell.exe]]),'-NoLogo','-NoProfile','-NonInteractive','-STA','-WindowStyle','Hidden','-Command',ps}},
        function(ok,r)
            dialog=false
            if not ok or r.status~=0 then notify('File picker unavailable  ·  Drop a file here');return end
            local mode='replace'
            for file in (r.stdout or ''):gmatch('[^\r\n]+') do
                if sub then command('sub-add',file,'select');set('sub-visibility',true)
                else command('loadfile',file,mode);mode='append';set('pause',false) end
            end
            wake()
        end)
end
local function prompt(isTime)
    local input=require 'mp.input'
    input.get({
        prompt=isTime and 'Jump to time  (hh:mm:ss)' or 'Open location',
        submit=function(s)
            input.terminate()
            if isTime then
                if not s:match('^%d[%d:%.]*$') then notify('Enter a time like 12:34');return end
                local v=0
                for n in s:gmatch('[^:]+') do
                    if not tonumber(n) then notify('Invalid time');return end
                    v=v*60+tonumber(n)
                end
                command('seek',v,'absolute+exact')
            elseif s:match('%S') then command('loadfile',s,'replace');set('pause',false) end
            wake()
        end
    })
end

local function chooseRow(i)
    local row=menu and menu.rows and menu.rows[i]
    if not row or not row.action then return end
    if row.action=='page' then openMenu(row.arg,menu.page);return end
    if row.action~='sub-delay' and row.action~='audio-delay' then menu=nil end
    act(row.action,row.arg)
    wake()
end
local function menuNav(key)
    if not menu or not menu.rows then return end
    if key=='left' or key=='escape' then openMenu(menu.parent)
    elseif key=='enter' or key=='right' then chooseRow(menu.idx)
    else
        keyboard=true
        menu.idx=(menu.idx-1+(key=='down' and 1 or -1))%#menu.rows+1
        dirty()
    end
end
local aspects={'Default','16:9','4:3','1:1','16:10','2.21:1','2.35:1','2.39:1','5:4'}
local function ratio(k)
    local a,b=aspects[k]:match('([%d%.]+):(%d+)')
    return a and tonumber(a)/tonumber(b) or -1
end
local function trim(edge,amount)
    local p=native('video-params',{})
    if not p.w or not p.h then return end
    local opposite={left='right',right='left',top='bottom',bottom='top'}
    local size=(edge=='left' or edge=='right') and p.w or p.h
    trims[edge]=clamp(trims[edge]+amount,0,size-16-trims[opposite[edge]])
    local t=trims
    local w,h=p.w-t.left-t.right,p.h-t.top-t.bottom
    set('video-crop',(p.w==w and p.h==h) and '' or fmt('%dx%d+%d+%d',w,h,t.left,t.top))
    cropIndex=1
    notify('Crop '..edge..'  ·  '..trims[edge]..' px')
end
-- Shift+R marks a local segment. Copying original packets avoids re-encoding
-- and works even when the player has buffered the entire file.
local function record()
    local at=num('time-pos')
    if not at then return end
    if not clip then
        local file=str('path','')
        local fi=utils.file_info(file)
        if not fi or not fi.is_file or not flag('seekable') then notify('Clips need a local, seekable file');return end
        local dir=str('screenshot-dir','')
        dir=mp.command_native({'expand-path',dir~='' and dir or '~~desktop/'})
        if not dir or not utils.file_info(dir) then notify('Clip folder unavailable');return end
        clip={file=file,dir=dir,start=at}
        notify('Clip started  ·  Shift + R to save')
        return
    end
    local src=clip
    clip=nil
    if at-src.start<.1 then notify('Clip cancelled');return end
    local output=utils.join_path(src.dir,os.date('mpv-%Y%m%d-%H%M%S.mkv'))
    -- Resolve FFmpeg from absolute Windows PATH entries. Ignore the current
    -- working directory, which can be the folder containing the media.
    local ffmpeg
    for dir in (os.getenv('PATH') or ''):gmatch('[^;]+') do
        local folder=dir:gsub('^%s*"?',''):gsub('"?%s*$','')
        if folder:match('^%a:[/\\]') then
            local candidate=utils.join_path(folder,'ffmpeg.exe')
            local info=utils.file_info(candidate)
            if info and info.is_file then ffmpeg=candidate;break end
        end
    end
    if not ffmpeg then notify('Add FFmpeg to your PATH to save clips');return end
    notify('Saving clip…')
    mp.command_native_async({name='subprocess',playback_only=false,capture_stderr=true,
        args={ffmpeg,'-nostdin','-hide_banner','-v','error','-n','-ss',fmt('%.6f',src.start),
              '-protocol_whitelist','file','-i',src.file,'-t',fmt('%.6f',at-src.start),
              '-map','0:v:0?','-map','0:a?','-map_chapters','-1','-c','copy',
              '-avoid_negative_ts','make_zero',output}},
        function(ok,r)
            if ok and r.status==0 then notify('Clip saved  ·  '..output)
            else notify('Could not save clip  ·  Check FFmpeg and the file format') end
        end)
end
local function bookmark(slot,save)
    if save then
        local path=str('path')
        if not path then return end
        bookmarks[slot]={path=path,t=num('time-pos',0)}
        notify('Bookmark '..slot..'  ·  '..clock(bookmarks[slot].t))
    else
        local b=bookmarks[slot]
        if not b then notify('Bookmark '..slot..' is empty');return end
        if b.path==str('path') then command('seek',b.t,'absolute+exact')
        else command('loadfile',b.path,'replace',-1,'start='..tostring(b.t)) end
        wake()
    end
end
local function crop()
    trims={top=0,right=0,bottom=0,left=0}
    local p=native('video-params',{})
    if not p.w or not p.h then return end
    cropIndex=cropIndex%#aspects+1
    local ar=ratio(cropIndex)/(p.par or 1)
    if ar<0 then set('video-crop','')
    else
        local w=floor(min(p.w,p.h*ar)/2)*2
        local h=floor(min(p.h,p.w/ar)/2)*2
        set('video-crop',fmt('%dx%d+%d+%d',w,h,floor((p.w-w)/2),floor((p.h-h)/2)))
    end
    notify('Crop  ·  '..aspects[cropIndex])
end
local function loopName()
    if str('loop-file','no')~='no' then return 'One' end
    if str('loop-playlist','no')~='no' then return 'All' end
    return 'Off'
end
local function play()
    if flag('idle-active') then chooseFile(false);return end
    if flag('eof-reached') then command('seek',0,'absolute');set('pause',false)
    else command('cycle','pause') end
    wake()
end
act=function(k,v)
    local d=tonumber(v)
    if menu and (k=='left' or k=='right' or k=='up' or k=='down' or k=='enter' or k=='escape') then menuNav(k);return end
    if k=='menu' or k=='playlist' or k=='rate-menu' or k=='tracks' or k=='info' or k=='chapters' then openMenu(k);return end
    if k=='open' then chooseFile(false)
    elseif k=='subfile' then chooseFile(true)
    elseif k=='goto' or k=='location' then prompt(k=='goto')
    elseif k=='quit' then command('quit')
    elseif k=='escape' then
        if flag('fullscreen') then set('fullscreen',false) else hidden=true end
    elseif k=='hide' then
        if hidden or now()>expires and not flag('pause') then wake() else hidden=true;menu=nil end
    elseif k=='stop' then
        if flag('fullscreen') then set('fullscreen',false) end
        command('stop')
    elseif k=='full' then command('cycle','fullscreen')
    elseif k=='min' then set('window-minimized',true)
    elseif k=='max' then command('cycle','window-maximized')
    elseif k=='play' or k=='enter' then play()
    elseif k=='time' then notify(clock(num('time-pos'))..'   /   '..clock(num('duration')));wake()
    elseif k=='remaining' then remaining=not remaining
    elseif k=='jump' then jump(d)
    elseif k=='left' or k=='right' then jump(k=='left' and -10 or 10)
    elseif k=='volume' then volume(d)
    elseif k=='up' or k=='down' then volume(k=='up' and 5 or -5)
    elseif k=='mute' then
        command('cycle','mute')
        notify(flag('mute') and 'Muted' or 'Volume  '..round(num('volume',100))..'%')
    elseif k=='next' or k=='prev' then
        local i=num('playlist-pos',0)+(k=='next' and 1 or -1)
        if (i<0 or i>=num('playlist-count',0)) and str('loop-playlist')=='no' then notify(k=='next' and 'End of playlist' or 'Start of playlist')
        else command('playlist-'..k,'weak') end
    elseif k=='entry' then command('playlist-play-index',d);set('pause',false)
    elseif k=='clear' then command('playlist-clear');notify('Other playlist entries cleared')
    elseif k=='chapter' or k=='gochapter' then
        local i=k=='chapter' and num('chapter',-1)+d or d
        if chapters[i+1] then set('chapter',i);notify(chapters[i+1].title or 'Chapter '..(i+1)) else notify('No chapter available') end
    elseif k=='audio' then cycleTrack('audio',1)
    elseif k=='subtitle' then cycleTrack('sub',d)
    elseif k=='aid' then selectTrack('audio',d)
    elseif k=='sid' then selectTrack('sub',d)
    elseif k=='toggle-sub' then
        if not num('sid') then cycleTrack('sub',1) else
            command('cycle','sub-visibility')
            notify(flag('sub-visibility') and 'Subtitles on' or 'Subtitles off')
        end
    elseif k=='sub-size' then
        local size=d==0 and 1 or clamp(num('sub-scale',1)+d,.25,4)
        set('sub-scale',size);notify('Subtitle size  '..round(100*size)..'%')
    elseif k=='audio-delay' or k=='sub-delay' then delayBy(k,d==0 and -num(k,0) or d)
    elseif k=='mark-audio' then markAudio=num('time-pos');notify('Audio position marked')
    elseif k=='mark-sub' then markSub=num('time-pos');notify('Subtitle position marked')
    elseif k=='apply-sync' then
        if markAudio and markSub then delayBy('sub-delay',markAudio-markSub);markAudio,markSub=nil,nil
        else notify('Mark audio and subtitle positions first') end
    elseif k=='reset-sync' then markAudio,markSub=nil,nil;set('sub-delay',0);notify('Subtitle timing reset')
    elseif k=='rate' then speed(d)
    elseif k=='fine' then speed(num('speed',1)+d)
    elseif k=='speedup' or k=='slowdown' then
        local seq={.1,.125,.16,.2,.25,.33,.5,.67,1,1.5,2,3,4,5,6.25,8,10,16,32}
        local cur=num('speed',1)
        if k=='speedup' then for _,r in ipairs(seq) do if r>cur+.001 then speed(r);break end end
        else for i=#seq,1,-1 do if seq[i]<cur-.001 then speed(seq[i]);break end end end
    elseif k=='aspect' then
        local index=1
        local cur=num('video-aspect-override',-1)
        for i=2,#aspects do if abs(ratio(i)-cur)<.001 then index=i end end
        index=index%#aspects+1
        set('video-aspect-override',ratio(index));notify('Aspect ratio  ·  '..aspects[index])
    elseif k=='crop' then crop()
    elseif k=='trim' or k=='undo-trim' then trim(v,k=='trim' and 1 or -1)
    elseif k=='remember' or k=='recall' then bookmark(d,k=='remember')
    elseif k=='record' then record()
    elseif k=='device' then
        local list=native('audio-device-list',{})
        if #list>0 then
            local selected=list[1]
            for i,device in ipairs(list) do
                if device.name==str('audio-device') then selected=list[i%#list+1];break end
            end
            set('audio-device',selected.name)
            notify(selected.description or selected.name)
        else notify('No audio device available') end
    elseif k=='deinterlace' then set('deinterlace',str('deinterlace')=='yes' and 'no' or 'yes');notify('Deinterlace  ·  '..str('deinterlace','auto'))
    elseif k=='autoscale' then set('video-unscaled',str('video-unscaled')=='no' and 'yes' or 'no');notify(str('video-unscaled')=='no' and 'Fit to window' or 'Original size')
    elseif k=='zoom' or k=='scale' then
        local z={.25,.5,1,2}
        if k=='zoom' then zoomIndex=(zoomIndex+d-1)%4+1;d=z[zoomIndex]
        else for i,s in ipairs(z) do if d==s then zoomIndex=i end end end
        if flag('fullscreen') then set('video-zoom',math.log(d)/math.log(2))
        else set('video-zoom',0);set('window-scale',d) end
        notify('Zoom  '..round(100*d)..'%')
    elseif k=='zoom-step' then
        local z=clamp(num('video-zoom',0)+d,-3,3)
        set('video-zoom',z);notify('Zoom  '..round(100*2^z)..'%')
    elseif k=='loop' then
        local m=loopName()
        set('loop-file',m=='All' and 'inf' or 'no');set('loop-playlist',m=='Off' and 'inf' or 'no')
        notify('Repeat  ·  '..loopName())
    elseif k=='shuffle' then
        if num('playlist-count',0)<2 then notify('Add more files to shuffle')
        else shuffled=not shuffled;command(shuffled and 'playlist-shuffle' or 'playlist-unshuffle');notify(shuffled and 'Shuffle on' or 'Shuffle off') end
    elseif k=='snapshot' then mp.commandv('screenshot','subtitles')
    end
    dirty()
end
mp.register_script_message('action',act)

menuData=function(page)
    local rows,heading={},'Playback'
    local function add(text,action,arg,hint,active)
        rows[#rows+1]={text=text,action=action,arg=arg,hint=hint,active=active}
    end
    local function sub(text,id) add(text,'page',id,'>') end
    local idle=flag('idle-active')
    if page=='menu' then
        heading='Player menu'
        add('Open media…','open',nil,'Ctrl + O')
        add('Open location…','location',nil,'Ctrl + N')
        if not idle then
            add(flag('pause') and 'Play' or 'Pause','play',nil,'Space')
            sub('Audio & subtitles','tracks')
            sub('Playback speed','rate-menu')
            sub('Playlist','playlist')
            if #chapters>0 then sub('Chapters','chapters') end
            sub('Video','picture')
            sub('Media information','info')
            add('Stop','stop',nil,'S')
        end
        add('Quit','quit',nil,'Ctrl + Q')
    elseif page=='tracks' then
        heading='Audio & subtitles'
        sub('Audio','audio-menu');sub('Subtitles','sub-menu')
        add('Add subtitle file…','subfile')
        sub('Subtitle delay','sub-delay')
        sub('Audio delay','audio-delay')
    elseif page=='sub-delay' or page=='audio-delay' then
        local subDelay=page=='sub-delay'
        heading=(subDelay and 'Subtitle' or 'Audio')..fmt(' delay  ·  %+d ms',round(num(page,0)*1000))
        add('Earlier by 50 ms',page,-.05,subDelay and 'G' or 'J')
        add('Later by 50 ms',page,.05,subDelay and 'H' or 'K')
        add('Reset delay',page,0)
    elseif page=='audio-menu' or page=='sub-menu' then
        local subPage=page=='sub-menu'
        heading=subPage and 'Subtitles' or 'Audio'
        local visible=flag('sub-visibility',true) and num('sid')~=nil
        if subPage then add('Off','sid',nil,nil,not visible) end
        for _,t in ipairs(native('track-list',{})) do
            if t.type==(subPage and 'sub' or 'audio') then
                add(trackname(t),subPage and 'sid' or 'aid',t.id,(t.codec or ''):upper(),t.selected and (not subPage or visible))
            end
        end
        if subPage then add('Add subtitle file…','subfile') end
        if #rows==0 then add('No audio tracks') end
    elseif page=='rate-menu' then
        heading='Playback speed'
        local cur=num('speed',1)
        local speeds={.25,.5,.75,1,1.25,1.5,1.75,2}
        local has=false
        for _,v in ipairs(speeds) do if abs(v-cur)<.001 then has=true end end
        if not has then speeds[#speeds+1]=cur;table.sort(speeds) end
        for _,v in ipairs(speeds) do add(v==1 and 'Normal' or v..'×','rate',v,v==1 and '1×' or nil,abs(cur-v)<.001) end
    elseif page=='playlist' then
        local count=num('playlist-count',0)
        heading='Playlist  ·  '..count
        if count>1 then
            add('Shuffle','shuffle',nil,shuffled and 'On' or 'Off')
            add('Repeat','loop',nil,loopName())
        end
        for i,t in ipairs(native('playlist',{})) do
            add(i..'    '..(t.title or filetitle(t.filename)),'entry',i-1,nil,t.current)
        end
        if count==0 then add('Open media…','open',nil,'Ctrl + O') end
    elseif page=='chapters' then
        heading='Chapters'
        for i,t in ipairs(chapters) do add(t.title or 'Chapter '..i,'gochapter',i-1,clock(t.time),num('chapter')==i-1) end
        if #rows==0 then add('No chapters') end
    elseif page=='picture' then
        heading='Video'
        add('Fullscreen','full',nil,'F',flag('fullscreen'))
        add('Cycle aspect ratio','aspect',nil,'A')
        add('Cycle crop','crop',nil,'C')
        add('Deinterlace','deinterlace',nil,'D',flag('deinterlace',false))
        add('Take snapshot','snapshot',nil,'Shift + S')
    elseif page=='info' then
        heading='Media information'
        add(title())
        add('Duration',nil,nil,clock(num('duration')))
        add('Video',nil,nil,str('video-format','—'):upper())
        add('Resolution',nil,nil,str('width','—')..' × '..str('height','—'))
        add('Frame rate',nil,nil,fmt('%.2f fps',num('container-fps',0)))
        add('Audio',nil,nil,str('audio-codec-name','—'):upper())
        add('Sample rate',nil,nil,str('audio-params/samplerate','—')..' Hz')
    end
    return heading,rows
end
local function drawMenu(idle)
    local m=menu
    local heading,rows=menuData(m.page)
    m.rows=rows
    if m.initial then
        for i,v in ipairs(rows) do if v.active then m.idx=i;break end end
        m.initial=false
    end
    local rw=min(W-26,(m.page=='playlist' or m.page=='chapters') and 410 or 330)
    local rowH=H<410 and 32 or 38
    local bottom=(m.x or idle) and 12 or 109
    local count=min(#rows,max(1,floor((H-80-bottom)/rowH)))
    local rh=count*rowH+64
    local x=clamp(m.x or W-rw-25,12,W-rw-12)
    local y=clamp(m.y or H-rh-bottom,10,H-rh-10)
    m.idx=clamp(m.idx,1,#rows)
    m.first=clamp(m.first,max(1,m.idx-count+1),min(m.idx,max(1,#rows-count+1)))
    m.count=count
    region('dismiss',0,0,W,H,'dismiss')
    region('panel',x,y,rw,rh)
    box(x-1,y-1,rw+2,rh+2,13,white,.16)
    box(x,y,rw,rh,12,panel,.992)
    if m.parent then
        if region('back-menu',x+3,y+5,40,40,'back-menu') then dot(x+23,y+25,16,white,.1) end
        icon('back',x+23,y+25,.71)
    end
    label(x+(m.parent and 47 or 19),y+25,heading,20,true,white,4)
    if region('x-menu',x+rw-44,y+4,40,40,'dismiss') then dot(x+rw-24,y+24,15,white,.1) end
    icon('close',x+rw-24,y+24,.82)
    box(x+15,y+48,rw-30,1,0,white,.14)
    for j=1,count do
        local i=m.first+j-1
        local r=rows[i]
        local Y=y+54+rowH*(j-1)
        local hot=region('row'..i,x+7,Y,rw-14,rowH,'row',i)
        if hot and not keyboard then m.idx=i end
        if (hot and not keyboard or keyboard and m.idx==i) and r.action then box(x+8,Y,rw-16,rowH,6,white,.11) end
        local mid=Y+rowH/2
        local hint=r.hint and fit(r.hint,120,14)
        local space=hint and min(121,#hint*7+14) or 0
        if hint=='>' then icon('arrow',x+rw-26,mid,1,gray)
        elseif hint then label(x+rw-22,mid,hint,14,false,gray,6) end
        if r.active then icon('check',x+25,mid,.93,red) end
        local pad=r.active and 44 or 20
        label(x+pad,mid,fit(r.text,rw-space-pad-20,17),17,r.active and 600 or false,white,4)
    end
    if #rows>count then
        local h=count*rowH
        box(x+rw-6,y+54+h*(m.first-1)/#rows,3,h*count/#rows,2,white,.38)
    end
end

local function button(id,name,x,y,size,tooltip,fn,arg,r)
    r=r or 24
    local hot=region(id,x-r,y-r,2*r,2*r,fn or id,arg) and not menu
    if hot then
        if id=='quit' then dot(x,y,r*.93,red,.95) else dot(x,y,r*.94,white,.14) end
        if tooltip then tip={text=tooltip,x=x,y=y-r-23,id=id} end
        if id=='mute' then volumeUntil=now()+.55 end
    end
    icon(name,x,y,size*(hot and 1.07 or 1))
end
local function windowButtons()
    if flag('fullscreen') then return end
    button('min','min',W-119,30,1,nil,nil,nil,20)
    button('max',flag('window-maximized') and 'unmax' or 'max',W-76,30,.95,nil,nil,nil,20)
    button('quit','close',W-33,30,1,nil,nil,nil,20)
end
local function idleScreen()
    box(0,0,W,H,0,'100E0E')
    -- Folded-edge motif, kept away from the central file target.
    for i=0,30 do
        local v=1-i/30
        local cut=W*v*.34
        poly({0,0,cut,0,cut-H*.53,H,0,H},'271591',.012)
        poly({W,H,W-cut,H,W-cut+H*.53,0,W,0},'200B7A',.012)
    end
    poly({0,0,W*.135,0,0,min(H,W*.26)},'24169B',.17)
    poly({W,H,W*.865,H,W,max(0,H-W*.26)},'2D1594',.18)
    local y=H*.5-5
    local x=W*.5
    local function logo(a,b,k)
        local function part(p,c)
            for i=1,#p,2 do p[i]=a+k*p[i];p[i+1]=b+k*p[i+1] end
            poly(p,c)
        end
        part({-23,-32,30,-2,30,2,10,13,-23,-6},'201AFF')
        part({-23,32,-23,6,10,-13,30,-2,30,2},'1206C9')
        part({-23,-32,-4,-21,-4,21,-23,32},red)
        part({-23,32,-4,21,-4,11},'10059B')
    end
    if H>300 then logo(x,y-83,1.06) else y=y-20 end
    label(x,y-10,'Drop a video here',33,true)
    local hot=region('open',x-88,y+32,176,46,'open') and not menu
    box(x-88,y+32,176,46,6,hot and 'DBDBDB' or white)
    icon('folder',x-51,y+55,.8,'100F0F')
    label(x+13,y+54,'Open file',20,true,'100F0F')
    label(x,y+105,'Ctrl + O',15,600,gray)
    label(26,28,'mpv',22,true,white,4,.92)
    windowButtons()
end
local shadeCache={}
local function shades()
    local key=fmt('%d/%d/%d/%.3f',W,H,round(255*alpha),sy)
    if shadeCache.key==key then lines[#lines+1]=shadeCache.s;return end
    local old=lines;lines={}
    local function gradient(amount,steps,opacity,bottom)
        local last=0
        for i=1,steps do
            local current=round(amount*i/steps/sy)*sy
            local a=opacity*(1-(i-.5)/steps)^1.38
            box(0,bottom and H-current or last,W,current-last,0,'000000',a)
            last=current
        end
    end
    gradient(min(H*.36,166),60,.8,false)
    gradient(min(H*.53,242),84,.94,true)
    shadeCache={key=key,s=table.concat(lines,'\n')}
    lines=old;lines[#lines+1]=shadeCache.s
end
local rail,volrect
local function bubble(x,y,s,maxWidth)
    local w=min(W-24,maxWidth or 330,max(65,#s*8.1+28))
    x=clamp(x,w/2+10,W-w/2-10)
    box(x-w/2,y-17,w,34,6,'181616',.97)
    label(x,y-.7,fit(s,w-12,16),16,600)
end
local function timeline(pad,ry,time,duration,canSeek)
    local w=W-2*pad
    local f=duration>0 and clamp(time/duration,0,1) or 0
    local hot=false
    rail={x=pad,w=w,y=ry}
    if canSeek then
        hot=region('seek',pad-4,ry-14,w+8,28,'seek') and not menu
        if drag=='seek' then hot=true;f=clamp((mx-pad)/w,0,1) end
    end
    local thick=hot and 7 or 4.5
    box(pad,ry-thick/2,w,thick,thick/2,white,.34)
    if duration>0 then
        local cache=num('demuxer-cache-duration',0)
        if cache>1 then box(pad,ry-thick/2,w*clamp((time+cache)/duration,0,1),thick,thick/2,white,.31) end
        if #chapters<120 then
            for _,ch in ipairs(chapters) do
                local xp=w*ch.time/duration
                if xp>4 and xp<w-4 then box(pad+xp-1,ry-thick/2,2,thick,0,white,.7) end
            end
        end
        box(pad,ry-thick/2,w*f,thick,thick/2,red)
        if canSeek then dot(pad+w*f,ry,hot and 8.5 or 6,red) end
        if hot then
            local t=duration*clamp((mx-pad)/w,0,1)
            local text=clock(t)
            for i=#chapters,1,-1 do
                local ch=chapters[i]
                if t>=ch.time then
                    if ch.title and ch.title~='' then text=clock(t)..'    '..ch.title end
                    break
                end
            end
            if drag~='seek' then dot(clamp(mx,pad,pad+w),ry,4,white,.93) end
            bubble(mx,ry-36,text)
        end
    end
end
local function volumeBar(x,y)
    local visible=not menu and (drag=='volume' or now()<volumeUntil)
    if not visible then return end
    local maxVol=num('volume-max',125)
    local val=flag('mute') and 0 or num('volume',100)
    local top=y-188
    volrect={x=x,y=top+42,h=105}
    local p=volrect
    if region('vol-bg',x-27,top,54,169,'vol-bg') then volumeUntil=now()+.48 end
    region('volume',x-20,p.y-9,40,p.h+18,'volume')
    box(x-26,top,52,164,8,'1B1919',.96)
    label(x,top+18,round(val)..'%',14,600)
    box(x-2.5,p.y,5,p.h,2.5,white,.32)
    local h=p.h*clamp(val/maxVol,0,1)
    box(x-2.5,p.y+p.h-h,5,h,2.5,white)
    if maxVol>100 then box(x-6,p.y+p.h*(1-100/maxVol),12,1,0,white,.6) end
    dot(x,p.y+p.h-h,6.5,red)
    tip=nil
end
local function player()
    local fs=flag('fullscreen')
    local paused=flag('pause') or flag('eof-reached')
    local t,duration=num('time-pos',0),num('duration',0)
    local compact=W<740
    local pad=compact and 19 or clamp(W*.026,27,51)
    local y=H-(compact and 39 or 47)
    local ry=H-(compact and 80 or 96)
    local spacing=compact and 47 or 58
    local base=pad+14
    shades()
    button('stop','back',base,38,1.13,nil)
    local extra
    local ch=chapters[num('chapter',-1)+1]
    if ch and ch.title and ch.title~='' then extra=ch.title
    elseif num('playlist-count',0)>1 then extra=fmt('%d of %d',num('playlist-pos',0)+1,num('playlist-count')) end
    local tx=base+37
    local avail=W-tx-(fs and 32 or 154)-(recording() and 80 or 0)
    local ts=compact and 20 or 23
    label(tx,extra and 28 or 37,fit(title(),avail,ts),ts,600,white,4)
    if extra then
        label(tx,51,fit(extra,avail,16),16,false,gray,4)
        if #chapters>0 then region('chapters',tx,42,avail,23,'chapters') end
    end
    windowButtons()
    timeline(pad,ry,t,duration,duration>0 and flag('seekable',false))
    local k=compact and .89 or 1
    local r=compact and 22 or 25
    button('play',paused and 'play' or 'pause',base,y,k*1.12,paused and 'Play' or 'Pause',nil,nil,r)
    local vx=base+spacing
    if W>=525 then
        button('rew','rew',vx,y,k*1.09,'Back 10 seconds','jump',-10,r)
        button('fwd','fwd',vx+spacing,y,k*1.09,'Forward 10 seconds','jump',10,r)
        vx=vx+2*spacing
    end
    local mute=flag('mute') or num('volume',0)<=0
    button('mute',mute and 'muted' or num('volume',0)>45 and 'sound' or 'quiet',vx,y,k*1.03,nil,nil,nil,r)
    local rx=W-base
    button('full',fs and 'restore' or 'full',rx,y,k,fs and 'Exit fullscreen' or 'Fullscreen',nil,nil,r)
    rx=rx-spacing
    if W>=600 then
        button('rate-menu','rate',rx,y,k,'Playback speed',nil,nil,r)
        rx=rx-spacing
        button('tracks','tracks',rx,y,k,'Audio & subtitles',nil,nil,r)
        rx=rx-spacing
        if W>=690 then button('playlist','list',rx,y,k,'Playlist',nil,nil,r);rx=rx-spacing end
        if num('playlist-count',0)>1 and W>=830 then button('next','next',rx,y,k,'Next video',nil,nil,r);rx=rx-spacing end
    else button('menu','more',rx,y,k,'More options',nil,nil,r);rx=rx-spacing end
    local x0=vx+(compact and 31 or 39)
    local space=rx+spacing-r-x0
    local time=remaining and duration>0 and ('−'..clock(duration-t)) or clock(t)
    if duration>0 and space>155 then time=time..'  /  '..clock(duration) end
    if space>65 then
        label(x0,y-.7,time,compact and 16 or 18,600,white,4)
        region('remaining',x0-6,y-19,min(space,10*#time+14),38,'remaining')
    end
    if tip and tip.id==hoverId and now()-hoverAt>.32 then bubble(tip.x,tip.y,tip.text) end
    volumeBar(vx,y)
end

local lastMargin,lastCursor=-1,nil
local originalCursor=str('cursor-autohide','2400')
local function dimensions()
    local w,h=mp.get_osd_size()
    if not w or w<=0 or h<=0 then return false end
    local density=clamp(num('display-hidpi-scale',1),1,2)
    local scale=min(w/418,h/270,clamp((w/1280)^.53,.81,2.8)*(.8+density*.2)*clamp(opts.scale,.6,1.7))
    W,H=round(w/scale),round(h/scale)
    sx,sy=W/w,H/h
    return true
end
local function mousePosition()
    local x,y=mp.get_mouse_pos()
    mx,my=x*sx,y*sy
end
local function keepVisible()
    return menu or drag or pressed or now()<volumeUntil or (mx>=0 and mx<W and my>=0 and my<H and (my>H-107 or my<68))
end
local tick=mp.add_periodic_timer(.05,function() dirty() end)
tick:stop()
render=function()
    if not dimensions() then return end
    local idle=flag('idle-active') or not str('path')
    local n=now()
    local pinned=keepVisible() or flag('pause') or flag('eof-reached')
    alpha=idle and 1 or hidden and 0 or pinned and 1 or clamp((expires-n)/.2,0,1)
    local cursor=(idle or (not hidden and keepVisible())) and 'no' or originalCursor
    if lastCursor~=cursor then mp.set_property('cursor-autohide',cursor);lastCursor=cursor end
    local margin=not idle and alpha>0 and round((W<740 and 86 or 104)*720/H) or 0
    if margin~=lastMargin then
        lastMargin=margin
        set('user-data/osc/margins',{b=margin/720,t=0,l=0,r=0})
        set('sub-margin-y-offset',max(0,margin-15))
    end
    lines,regions,tip={}, {},nil
    if idle then idleScreen() elseif alpha>0 then player() end
    alpha=1
    if recording() and not idle then
        local x=W-(flag('fullscreen') and 90 or 222)
        box(x,17,68,26,13,'141414',.89)
        dot(x+14,30,4.5,red)
        label(x+42,30,'REC',14,true)
    end
    if menu then drawMenu(idle) end
    if toast and toast.untilTime>n then
        local sz=17
        local width=min(W-32,max(120,#toast.text*8.9+44))
        alpha=clamp((toast.untilTime-n)/.14,0,1)
        local y=H*.5
        if idle then y=H-37 end
        box((W-width)/2,y-23,width,46,8,'151313',.91)
        label(W/2,y-1,fit(toast.text,width-20,sz),sz,600)
        alpha=1
    else toast=nil end
    local data=table.concat(lines,'\n')
    if ui.res_x~=W or ui.res_y~=H or ui.data~=data then
        ui.res_x,ui.res_y,ui.data=W,H,data
        if data=='' then ui:remove() else ui:update() end
    end
    local running=not idle and not hidden and (n<expires or not flag('pause') and pinned)
    if running or toast or n<volumeUntil or tip and n-hoverAt<.42 then
        if not tick:is_enabled() then tick:resume() end
    else tick:kill() end
end
local function scrub(final)
    if drag=='seek' and rail then
        local v=clamp((mx-rail.x)/rail.w,0,1)*num('duration',0)
        if final or now()-lastSeek>.085 then
            lastSeek=now()
            command('seek',v,final and 'absolute+exact' or 'absolute+keyframes')
        end
    elseif drag=='volume' and volrect then
        local v=round(clamp(1-(my-volrect.y)/volrect.h,0,1)*num('volume-max',125))
        volume(v,true)
        toast=nil
        volumeUntil=now()+.6
    end
end
local function pointerMove()
    mousePosition()
    keyboard=false
    if pressed and pressed.id=='canvas' and not drag and not flag('fullscreen') and
        (abs(mx-pressed.x)>4 or abs(my-pressed.y)>4) then
        pressed=nil
        command('begin-vo-dragging')
    end
    if drag then scrub(false) end
    local p=hit()
    local id=p and p.id or nil
    if id~=hoverId then hoverId,hoverAt=id,now() end
    wake()
end
local function activate(p)
    if p.fn=='row' then chooseRow(p.arg)
    elseif p.fn=='dismiss' then openMenu(nil)
    elseif p.fn=='back-menu' then openMenu(menu and menu.parent)
    elseif p.fn then act(p.fn,p.arg) end
end
local lastClick
local function left(ev)
    if ev.canceled then pressed,drag=nil,nil;dirty();return end
    mousePosition()
    if ev.event=='down' or ev.event=='press' then
        local p=hit()
        pressed=p or {id='canvas',x=mx,y=my}
        if p and (p.id=='seek' or p.id=='volume') then
            drag=p.id
            scrub(false)
        end
        wake()
    end
    if ev.event=='up' or ev.event=='press' then
        local p=hit()
        if drag then scrub(true)
        elseif pressed and p and pressed.id==p.id then activate(p)
        elseif pressed and pressed.id=='canvas' and opts.click_pause and not flag('idle-active') then
            if lastClick then lastClick:kill() end
            lastClick=mp.add_timeout(num('input-doubleclick-time',300)/1000+.04,play)
        end
        pressed,drag=nil,nil
        wake()
    end
end
local function doubleClick()
    if lastClick then lastClick:kill();lastClick=nil end
    pressed,drag=nil,nil
    mousePosition()
    if not hit() and not menu then act('full') end
    wake()
end
local function wheel(axis,dir)
    return function(e)
        if e.event=='up' or e.canceled then return end
        local value=e.scale or 1
        if menu and menu.rows and axis=='vertical' then
            menu.scroll=(menu.scroll or 0)-dir*value
            if abs(menu.scroll)>=1 then
                local steps=floor(abs(menu.scroll))
                local nextIndex=clamp(menu.idx-dir*steps,1,#menu.rows)
                menu.idx=nextIndex;menu.scroll=0;keyboard=true;dirty()
            end
        elseif axis=='sub' then act('sub-size',dir*value*.1)
        elseif axis=='horizontal' or (hit() or {}).id=='seek' then jump(dir*value*3)
        else volume(dir*value*5) end
    end
end
local bind=mp.add_forced_key_binding
bind('MOUSE_MOVE','move',pointerMove)
bind('MOUSE_LEAVE','leave',function() mx,my=-1,-1;hoverId=nil;dirty() end)
bind('MBTN_LEFT','click',left,{complex=true})
bind('MBTN_LEFT_DBL','double',doubleClick)
bind('MBTN_RIGHT','menu',function() mousePosition();openMenu('menu') end)
bind('MBTN_MID','show',function() act('hide') end)
for _,p in ipairs({{'WHEEL_UP','vertical',1},{'WHEEL_DOWN','vertical',-1},{'WHEEL_RIGHT','horizontal',1},{'WHEEL_LEFT','horizontal',-1},{'Ctrl+WHEEL_UP','sub',1},{'Ctrl+WHEEL_DOWN','sub',-1}}) do
    bind(p[1],p[1],wheel(p[2],p[3]),{complex=true,scalable=true})
end
mp.observe_property('osd-dimensions','native',function() if dimensions() and mx>=0 then mousePosition() end;dirty() end)
mp.observe_property('chapter-list','native',function(_,v) chapters=v or {};dirty() end)
mp.observe_property('pause','bool',wake)
mp.observe_property('fullscreen','bool',wake)
for _,key in ipairs({'idle-active','media-title','playlist-pos','playlist-count','eof-reached','window-maximized','speed','mute','volume','aid','sid','sub-visibility','seekable','duration'}) do
    mp.observe_property(key,'none',dirty)
end
mp.register_event('file-loaded',function()
    markAudio,markSub=nil,nil
    menu,drag,pressed,toast=nil,nil,nil,nil
    cropIndex=1
    trims={top=0,right=0,bottom=0,left=0}
    wake()
end)
mp.register_event('seek',dirty)
mp.register_event('end-file',function()
    clip=nil
    menu,drag,pressed,toast=nil,nil,nil,nil
    wake()
end)
mp.register_event('shutdown',function()
    ui:remove()
    mp.set_property('cursor-autohide',originalCursor)
    set('sub-margin-y-offset',0)
    set('user-data/osc/margins',{l=0,r=0,t=0,b=0})
end)
wake()
