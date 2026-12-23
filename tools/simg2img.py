#!/usr/bin/env python3
"""Convert an Android sparse image to a raw image (minimal simg2img).

Usage: simg2img.py <sparse.img> <raw.img>
"""
import struct
import sys

SPARSE_MAGIC = 0xED26FF3A
CHUNK_RAW, CHUNK_FILL, CHUNK_DONT_CARE, CHUNK_CRC32 = 0xCAC1, 0xCAC2, 0xCAC3, 0xCAC4


def is_sparse(path):
    with open(path, "rb") as f:
        head = f.read(4)
    return len(head) == 4 and struct.unpack("<I", head)[0] == SPARSE_MAGIC


def convert(src, dst):
    with open(src, "rb") as fin, open(dst, "wb") as fout:
        hdr = fin.read(28)
        magic, _maj, _min, file_hdr_sz, chunk_hdr_sz, blk_sz, total_blks, total_chunks, _ = \
            struct.unpack("<I4H4I", hdr)
        if magic != SPARSE_MAGIC:
            raise SystemExit(f"{src}: not a sparse image")
        fin.seek(file_hdr_sz)
        for _ in range(total_chunks):
            chdr = fin.read(chunk_hdr_sz)
            ctype, _res, chunk_blks, total_sz = struct.unpack("<2H2I", chdr[:12])
            data_sz = total_sz - chunk_hdr_sz
            out_sz = chunk_blks * blk_sz
            if ctype == CHUNK_RAW:
                remaining = data_sz
                while remaining:
                    buf = fin.read(min(remaining, 1 << 20))
                    fout.write(buf)
                    remaining -= len(buf)
            elif ctype == CHUNK_FILL:
                pattern = fin.read(4)
                block = pattern * (blk_sz // 4)
                for _ in range(chunk_blks):
                    fout.write(block)
            elif ctype == CHUNK_DONT_CARE:
                fout.seek(out_sz, 1)
            elif ctype == CHUNK_CRC32:
                fin.read(data_sz)
            else:
                raise SystemExit(f"unknown chunk type 0x{ctype:04x}")
        fout.truncate(total_blks * blk_sz)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    convert(sys.argv[1], sys.argv[2])
