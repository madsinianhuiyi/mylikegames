from pathlib import Path
s=Path('web/platform.js').read_text(); a=s.index('function platformAction'); b=s.index('function updatePlatformGame',a); t=s[a:b]
stack=[]; q=None; esc=False
for i,c in enumerate(t):
 if q:
  if esc: esc=False
  elif c=='\\': esc=True
  elif c==q: q=None
 elif c in "'\"": q=c
 elif c=='{': stack.append(i)
 elif c=='}':
  if not stack: print('extra',repr(t[max(0,i-100):i+15])); break
  stack.pop()
  if not stack: print('balanced at',repr(t[max(0,i-120):i+20])); break
else: print('remaining',[(t.count(chr(10),0,i)+1,t[max(0,i-55):i+30]) for i in stack])
