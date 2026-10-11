import sys,xml.etree.ElementTree as E
from collections import Counter

def rows(path):
 node=E.parse(path).getroot().find('node')
 ids={e.attrib['id']:e for e in node.iter() if 'id' in e.attrib}
 cols=[c.findtext('mnemonic') for c in node.find('schema').findall('col')]
 for row in node.findall('row'):
  values={}
  for col,el in zip(cols,list(row)):
   if 'ref' in el.attrib:el=ids[el.attrib['ref']]
   for sub in el.iter():
    if 'id' in sub.attrib:ids.setdefault(sub.attrib['id'],sub)
   values[col]=el
  values['_ids']=ids
  yield values

def fmt(el):return el.attrib.get('fmt','') if el is not None else ''
def num(el):return int(el.text) if el is not None and el.tag!='sentinel' else 0

if sys.argv[1]=='tasks':
 rs=[]
 for r in rows(sys.argv[2]):
  if fmt(r.get('state'))=='Running':
   rs.append((num(r.get('duration')),num(r.get('start')),fmt(r.get('thread')),fmt(r.get('priority')),fmt(r.get('actor')),fmt(r.get('resume-function'))))
 for dur,start,*rest in sorted(rs,reverse=True)[:30]:print(round(dur/1e6,3),round(start/1e6,3),*rest,sep=' | ')
else:
 counts=Counter();threads=Counter();stackcounts=Counter()
 for r in rows(sys.argv[2]):
  bt=r.get('stack')
  if bt is None:continue
  fs=[]
  for f in bt.findall('frame'):
   if 'ref' in f.attrib:f=r['_ids'][f.attrib['ref']]
   b=f.find('binary')
   if b is not None and 'ref' in b.attrib:b=r['_ids'][b.attrib['ref']]
   fs.append(f.attrib.get('name','')+' ['+(b.attrib.get('name','') if b is not None else '')+']')
  key=next((f for f in fs if any(s in f for s in ['MusicUnderstanding','MusicAnalysisService','MusicAnalysis.','BNNS','Espresso'])),None)
  if key:
   counts[key]+=1;threads[fmt(r.get('thread'))]+=1;stackcounts[tuple(fs[:8])]+=1
 print('matching samples',sum(counts.values()),'threads',threads)
 for key,count in counts.most_common(25):print(count,key)
 for stack,count in stackcounts.most_common(8):print('\nSTACK',count,*stack,sep='\n')
