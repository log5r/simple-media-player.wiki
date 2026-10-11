import sys,xml.etree.ElementTree as E

def parse(path):
 node=E.parse(path).getroot().find('node');ids={e.attrib['id']:e for e in node.iter() if 'id'in e.attrib}
 cols=[c.findtext('mnemonic') for c in node.find('schema').findall('col')]
 rows=[{c:(ids[e.attrib['ref']] if 'ref'in e.attrib else e) for c,e in zip(cols,row)} for row in node.findall('row')]
 return rows,ids

def frames(el,ids):
 fs=[]
 for f in el.findall('frame'):
  if 'ref'in f.attrib:f=ids[f.attrib['ref']]
  b=f.find('binary')
  if b is not None and 'ref'in b.attrib:b=ids[b.attrib['ref']]
  fs.append(f.attrib.get('name','')+' ['+(b.attrib.get('name','') if b is not None else '')+']')
 return fs

tasks,tids=parse(sys.argv[1]);prof,pids=parse(sys.argv[2])
for r in tasks:
 if r['state'].attrib.get('fmt')!='Running' or 'KeyModelWrapper' not in r['actor'].attrib.get('fmt',''):continue
 dur=int(r['duration'].text)
 if dur<100e6:continue
 start=int(r['start'].text);thread=r['thread'].attrib['fmt']
 for sample in prof:
  if sample['thread'].attrib.get('fmt')!=thread or not start<=int(sample['time'].text)<start+dur:continue
  fs=frames(sample['stack'],pids)
  if not any('[MusicUnderstanding]'in f for f in fs) or any('signpost'in f for f in fs):continue
  print('Task:',r['task'].attrib.get('fmt'),'priority:',r['priority'].attrib.get('fmt'),'actor:',r['actor'].attrib.get('fmt'),'thread:',thread)
  print('Running start/duration ms:',start/1e6,dur/1e6,'CPU sample at ms:',int(sample['time'].text)/1e6)
  print('\n'.join(fs));sys.exit()
