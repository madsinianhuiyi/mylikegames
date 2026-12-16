function rect(x,y,w,h,c){ctx.fillStyle=c;ctx.fillRect(Math.round(x),Math.round(y),Math.round(w),Math.round(h))}
function line(x,y,x2,y2,c,w=1){ctx.strokeStyle=c;ctx.lineWidth=w;ctx.beginPath();ctx.moveTo(x,y);ctx.lineTo(x2,y2);ctx.stroke()}
function ring(x,y,r,c,w=1){ctx.strokeStyle=c;ctx.lineWidth=w;ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.stroke()}
function disc(x,y,r,c){for(let a=-r;a<=r;a++){let n=Math.round(Math.sqrt(r*r-a*a));rect(x-n,y+a,2*n+1,1,c)}}
function label(s,x,y,c=white,size=8,align='left',shadow=true){ctx.font='bold '+size+'px "PingFang SC",sans-serif';ctx.textAlign=align;ctx.textBaseline='middle';if(shadow){ctx.fillStyle=ink;ctx.fillText(s,x+.5,y+1)}ctx.fillStyle=c;ctx.fillText(s,x,y)}
function tag(s,x,y,c=gold){let w=[...s].reduce((n,t)=>n+(t.charCodeAt(0)>255?8:5),8);x=clamp(x,w/2+1,W-w/2-1);rect(x-w/2,y-6,w,12,'#101329e0');label(s,x,y,c,7.5,'center',false)}
function star(x,y,c=gold,r=3){rect(x-1,y-r,3,r*2+1,c);rect(x-r,y-1,r*2+1,3,c);rect(x,y,1,1,white)}
const patterns=[
 '...A......A.../..ABA....ABA../..ABBAAAABBA../..ABBBBBBBBA../.ABBBBBBBBBBA./.ABAAWWAWWAAA./.ABAAAWA AWAAA./..ABBAAAAABA../.ARRRRRRRRRA../RR.ABBDDBBAA../R.ABBBDBBBBA../..AWABBBBBWA../....AA..AA..../...ABB..BBA...',
 '..AAA....AAA../.ABBBAAABBBA../.ABWBBBBBWBA../..ABBBBBBBA.../.ABBAABBAABA../.ABBWABBWABA../.ARRWWAAWWRA../..AWWWWWWWA.../...ARRRRRRA.../..ABRBBBRBBA../..AWDDDDDWWA../...ADDDDDDA.../....AA..AA..../...ABB..BBA...',
 '....AAAAAA..../...AWWWWBBA.../..ABBBBRRBBA../..ABBBBBBBBAA./.ABBAAAAAAABBA/.AABWAAWAAWA../..AWWWAWWWWA../...AWWWWWWA.../..AABRRRBBA.../.ABABBBBBABA../.AWAADDDAAWA../....ADDDDA..../....AA..AA..../...ARR..RRA...',
 '.....AAA....../....AWWWA...../...ABBBBBA..../..ABBRRRBBA.../.ABBBBBBBBBA../.AWWWWWWWWWA../.AWWAAWWAAWA../.ABWWWRWWWBA../..ARRRRRRRA.../.AWWWWAWWWWA../.ABWWWWWWWBA../..ABBWWWWBA.../...AAAAAAA..../..ABB...BBA...',
 '...AA..AAA..../..ABBAABBAAA../.ABBBBBBBBBA../.AABBBBBBBBBA./..ARRRRRRRRA../.RAAWAAWAAWA../R.AWWWWWWWWA../...AWWWWWWA.../.AAABBBBBBAAA./ARRABWBBBWARRA/ARRABBBBBBARRA/.AAADDDDDDAAA./...ADA..ADA.../..ABB....BBA..',
 '....AAAAA...../...ABBBBBAAA../..ABBBBBBBBBA./..AAAAAABBAA../..AWAWAAWWA.../..AWAWAAWWA.../..AWWWWWWWA.../...AWWWWWA..../..ABBWRWBBA.../.ABBBWAWBBBA../.AWBBWRWBBWA../.AABBBBBBBAA../...ADDADDA..../..AWWA.AWWA...',
 '....AAAAAA..../..AABBBBBBAA../..ABBBBBBBBA../..ARRRRRRRRA../..AWAAWWAAWA../..AWAAWWAAWA../..AWWWWWWWWA../...AWWWWWWA.../..AWBRRRBWA.../.AWABWBBB AWA../.AWABWBBBAWA../..AADDDDDAA.../...ADA.ADA..../..AWWA.AWWA...',
 '.....AAAA...../...AABBBBAA.../..ABBBWWBBBA../..ABBAWWABBA../.ABBBBBBBBBBA./.AAAAAAAAAAAA./..AWAAWWAAWA../..AWWWWWWWWA../...ADDDDDDA.../..ABBDDDDBBA../..AWBBBBBBWA../...ADDDDDDA.../....AA..AA..../...ABB..BBA...',
 '......AA....../.....ABBA...../......AA....../...AAABBAAA.../..ABWWWWBBBA../.ABWWBBBBBBBA./.ABAAAAAAAABA./.ABAAWA AWAABA./.ABAAAAAAAABA./..ABBBBBBBBA../.ARRABBBBA RRA./.ARRADDDDARRA./....AA..AA..../...ABB..BBA...',
 '....AAAA....../...ABWWBAA..../...ABBBBBBA.../..ABBBBBBBBA../.AWWWWWWWWWAA./AAABBBBBBBAAAA/..ABWAAWAAWA../..ABWWWWWWWA../.ABBAWWWWAA.../.ABABWWBBBA.../..AWBBBBBBWA../...ABBBBBBA.../..ABBBBBBBBA../...ARR..RRA...',
 '....AAAAAA..../...ABBBBBBA.../..ABBDDDBBBA../..ABDDBBBBBBA./..ABAAAAAAA A../..ABAAWWAWWA../..ABBAAAAAAA../..ADBBBBBBA.../.RRARRRRRRA.../RRABBBBBBBAA../R.ABADDDABBA../..AAABB BBAAA../...ADA..ADA.../..ABB....BBA..',
 '...AAAAAAAA.../..ABBBBBBBBA../.AABWWBBWWBAA./ADABBBBBBB BADA/ADABBBAABB BADA/AAABABBBBABAAA/..ABAAAAAABA../AAABDDWWWDBAAA/ADABDDDD DDBADA/ADABBBBBBB BADA/ADARBBBBBBRADA/AAABBBBBBBBAAA/...AAAAAAAA...',
 '.....ARRA...../....ARRA....../...AABBBAA..../..ABBBBBBBA.../.ABBBWWBBBBA../.AAAAAAAAAAA../..AWAAWAAWA.../..AWWWWWWWA.../..ABAWWWABA.../.ABBBAAABBBA../.AWBRBBRB BWA../..ABBRRBBBA.../.ABBBBBBBBBA../...AAA..AAA...',
 '......AA....../......AA....../.AAAAABBAAAAA./ADBBAABBAABBDA/ADBA BBBBBABDA/ADABBBBBBBBADA/ADABWAWWAABADA/ADABBBBBBBBADA/ADDAAAAAAAADDA/ADBBDDDDDDBBDA/ADBBBBBBBBBBDA/ADAAARRRRAAADA/.AAAAAAAAAAAA.',
 '...AAAAAA.../..ABBBBBBA../.ABWWBBBBBA./.ABBBBBBBBA./ABBAABBAABBA/ABBAABBAABBA/ABBBBBBBBBBA/.ABBDDDDBBA./..AA....AA..',
 '....AAA..../...ABBBA.../..ABBBBBBA./..ABWBBABA./..ABBBBBBA./..ABWWWAAA./AABBBWWA.../ABBBBWWA.../.ABBBBA..../..AA.AA....',
 '.....AA...../....ABBA..../.AAAA BBAAAA./ABBBBBBBBBBA/.ABBBBBBBBA./..ABBBBBBA../..ABBBBBBA../.ABBB ABBB A./.ABAA..AABA./..A......A..'
].map(p=>p.replaceAll(' ','').split('/'))
const stampCache=new Map()
function sprite(kind,x,y,s=1,dir=1,t=0,color=library[kind]?.color||red){let step=(Math.floor(t/6)%2),key=[kind,color,step].join('.'),img=stampCache.get(key)
 if(!img){let a=patterns[kind],pal={A:ink,B:color,W:kind===12||kind===2||[4,5,6,7,9].includes(kind)?'#ffe0af':white,D:'#435079',R:kind===4?gold:'#ff5f4e'};img=document.createElement('canvas');img.width=16;img.height=16;let g=img.getContext('2d');a.forEach((row,j)=>[...row].forEach((v,i)=>{if(pal[v]){g.fillStyle=pal[v];g.fillRect(i+1+(step&&j>=a.length-2&&kind!==11&&kind!==13?(i<7?-1:1):0),j+16-a.length,1,1)}}));stampCache.set(key,img)}
 ctx.save();ctx.translate(Math.round(x),Math.round(y));ctx.scale(dir*s,s);ctx.imageSmoothingEnabled=false;ctx.drawImage(img,-8,-16);ctx.restore()}
function crate(x,y){rect(x-7,y-13,14,14,ink);rect(x-6,y-12,12,12,'#f6b858');rect(x-5,y-11,10,10,'#995437');line(x-5,y-11,x+5,y-1,'#e69a50',2);line(x-5,y-1,x+5,y-11,'#ffc772',2)}
function ball(x,y,r=5){disc(x,y,r+1,ink);disc(x,y,r,'#ff914b');line(x-r,y,x+r,y,'#783645');line(x,y-r,x,y+r,'#783645');rect(x-2,y-3,2,1,'#fff4b3')}
