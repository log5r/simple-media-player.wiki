from pathlib import Path
import hashlib, json, struct, sys
path = Path(sys.argv[1])
stat = path.stat()
result = {'path': str(path), 'fileSize': stat.st_size, 'allocatedBytes': stat.st_blocks * 512,
          'inode': stat.st_ino, 'topLevel': [], 'chunkOffsets': []}
containers = {b'moov', b'trak', b'mdia', b'minf', b'stbl'}
with path.open('rb') as stream:
    def inspect(start, end, trail):
        at = start
        while at + 8 <= end:
            stream.seek(at)
            size, kind = struct.unpack('>I4s', stream.read(8))
            header = 8
            if size == 1:
                if at + 16 > end:
                    raise ValueError('truncated extended box')
                size = struct.unpack('>Q', stream.read(8))[0]
                header = 16
            elif size == 0:
                size = end - at
            if size < header or at + size > end:
                raise ValueError(f'invalid {kind!r} box at {at}, size {size}, limit {end}')
            box_path = trail + '/' + kind.decode('latin1')
            if not trail:
                result['topLevel'].append({'type': kind.decode('latin1'), 'offset': at, 'size': size})
            if kind in containers:
                inspect(at + header, at + size, box_path)
            elif kind in {b'co64', b'stco'}:
                stream.seek(at + header)
                if size < header + 8:
                    raise ValueError('truncated chunk offset table')
                flags, count = struct.unpack('>II', stream.read(8))
                width = 8 if kind == b'co64' else 4
                if header + 8 + width * count > size:
                    raise ValueError('chunk count crosses table boundary')
                low, high, beyond = None, 0, 0
                digest = hashlib.sha256()
                for _ in range(count):
                    encoded = stream.read(width)
                    digest.update(encoded)
                    offset = int.from_bytes(encoded, 'big')
                    if offset >= stat.st_size:
                        raise ValueError(f'chunk offset {offset} outside file')
                    low = offset if low is None else min(low, offset)
                    high = max(high, offset)
                    beyond += offset > 0xffffffff
                result['chunkOffsets'].append({'path': box_path, 'count': count, 'flags': flags,
                                                'minOffset': low, 'maxOffset': high,
                                                'offsetsBeyondUInt32': beyond, 'tableSHA256': digest.hexdigest()})
            at += size
    inspect(0, stat.st_size, '')
print(json.dumps(result, indent=2))
