import sys,xml.etree.ElementTree as E
from collections import Counter
node=E.parse(sys.argv[1]).getroot().find('node');ids={e.attrib['id']:e for e in node.iter() if 'id'in e.attrib}
cols=[c.findtext('mnemonic') for c in node.find('schema').findall('col')]
counts=Counter();totals=Counter();example=[]
for row in node.findall('row'):
 r={c:(ids[e.attrib['ref']] if 'ref'in e.attrib else e) for c,e in zip(cols,row)}
 stack=r['stack'];fs=[]
 for f in stack.findall('frame'):
  if 'ref'in f.attrib:f=ids[f.attrib['ref']]
  b=f.find('binary')
  if b is not None and 'ref'in b.attrib:b=ids[b.attrib['ref']]
  fs.append((f.attrib.get('name',''),b.attrib.get('name','') if b is not None else ''))
 music=[n for n,b in fs if 'MusicAnalysis' in n]
 if music and not any(b in ['MusicUnderstanding','Espresso','CoreML'] for n,b in fs):
  counts[music[0]]+=1;totals[r['thread'].attrib.get('fmt','')]+=1
 if any(b=='MusicUnderstanding' for n,b in fs) and not example and not any('signpost' in n for n,b in fs):example=fs
print('App analysis samples with no framework/CoreML/Espresso frames:',sum(counts.values()),counts,'threads',totals)
print('Framework stack example:',*example,sep='\n')
