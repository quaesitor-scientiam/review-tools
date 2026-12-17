# trace: files in order ins.txt, gas.txt, v_base.txt, v_head.txt; size from the AT&T suffix or a register operand; want A when the masked count is not 0
FNR==1{f++}
f==1{ins[FNR]=$0; next}
f==2{split($0,a,"|"); if(a[2]!="") g[a[1]]=a[2]; next}
f==3{split($0,a,"|"); b[a[1]]=a[2]; next}
{split($0,a,"|"); h[a[1]]=a[2]}
function hex(s,  i,v){v=0; s=tolower(s); for(i=1;i<=length(s);i++) v=v*16+index("0123456789abcdef",substr(s,i,1))-1; return v}
END{for(n=3;n<=length(ins);n++){ if(!(n in g)) {skip++; continue}
 l=g[n]; sub(/^(rex[.A-Z]* |data16 )+/,"",l); split(l,w,/[ \t]+/); m=w[1]; ops=w[2]
 if(m ~ /^(sal|sar|shl|shr|rol|ror)[bwlq]$/){s=substr(m,4,1)} else {t=ops; if(match(t,/%[a-z0-9]+/)) r=substr(t,RSTART+1,RLENGTH-1); s=(r ~ /^r[0-9]+b$/)?"b":(r ~ /^r[0-9]+w$/)?"w":(r ~ /^r[0-9]+d$|^e/)?"l":(r ~ /^r/)?"q":(r ~ /l$|b$/)?"b":"w"}
 c=ops; sub(/^\$/,"",c); sub(/,.*/,"",c); if(c ~ /^0x/) cv=hex(substr(c,3)); else cv=c+0
 want=(cv % (s=="q"?64:32))==0?"R":"A"; cmp++
 sb=substr(b[n],1,1); sh=substr(h[n],1,1)
 if(sh=="O"){other++; ot[b[n]==h[n]?"same on base":"differs"]++; continue}
 if(sb!=want) wb++; if(sh!=want){wh++; if(wh<=15) print "HEAD WRONG " n " " ins[n] " => " g[n] " want " want " head " h[n] " base " b[n]}
 if(sb==want && sh!=want) reg++ }
 print "compared " cmp ", refused by as " skip ", other V error " other " (same on base " ot["same on base"]+0 "), wrong on base " wb+0 ", wrong on head " wh+0 ", right on base but wrong on head " reg+0}
