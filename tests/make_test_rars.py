"""Собирает тестовые RAR4/RAR5 архивы (метод «без сжатия») по спецификации RARLAB.

Использование: python3 make_test_rars.py ПАПКА
"""
import os
import struct
import sys
import time
import zlib

NOW = int(time.time())


# ---------- RAR 1.5–4.x ----------
RAR4_MARK = b"Rar!\x1a\x07\x00"


def crc16(b):
    return zlib.crc32(b) & 0xFFFF


def dos_time(t=NOW):
    lt = time.localtime(t)
    return ((lt.tm_year - 1980) << 25) | (lt.tm_mon << 21) | (lt.tm_mday << 16) | \
        (lt.tm_hour << 11) | (lt.tm_min << 5) | (lt.tm_sec // 2)


def rar4_main(flags=0):
    body = struct.pack("<BHHHI", 0x73, flags, 13, 0, 0)
    return struct.pack("<H", crc16(body)) + body


def rar4_file(name, data, unp_size=None, file_crc=None, flags=0, is_dir=False):
    nb = name.encode("utf-8")
    flags |= 0x8000
    if any(c > 0x7F for c in nb):
        flags |= 0x200  # имя в UTF-8 (флаг Unicode без нулевого байта)
    if is_dir:
        flags |= 0xE0
    unp_size = len(data) if unp_size is None else unp_size
    file_crc = zlib.crc32(data) if file_crc is None else file_crc
    attr = 0o40755 if is_dir else 0o100644
    head_size = 32 + len(nb)
    body = struct.pack("<BHHIIBIIBBHI", 0x74, flags, head_size, len(data), unp_size,
                       3, file_crc, dos_time(), 29, 0x30, len(nb), attr) + nb
    return struct.pack("<H", crc16(body)) + body + data


def rar4_end(flags=0):
    body = struct.pack("<BHH", 0x7B, 0x4000 | flags, 7)
    return struct.pack("<H", crc16(body)) + body


def rar4(entries):
    out = RAR4_MARK + rar4_main()
    for e in entries:
        out += rar4_file(*e) if isinstance(e, tuple) else e
    return out + rar4_end()


# ---------- RAR 5.0 ----------
RAR5_MARK = b"Rar!\x1a\x07\x01\x00"


def vint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def rar5_block(htype, hflags, fields, data=b""):
    payload = vint(htype) + vint(hflags) + fields
    size = vint(len(payload))
    return struct.pack("<I", zlib.crc32(size + payload)) + size + payload + data


def rar5_file(name, data, is_dir=False):
    nb = name.encode("utf-8")
    fflags = 0x0002 | (0x0001 if is_dir else 0x0004)  # mtime + (папка | CRC32)
    fields = vint(len(data))  # размер области данных
    fields += vint(fflags) + vint(len(data)) + vint(0o40755 if is_dir else 0o100644)
    fields += struct.pack("<I", NOW)
    if not is_dir:
        fields += struct.pack("<I", zlib.crc32(data))
    fields += vint(0) + vint(1) + vint(len(nb)) + nb  # store, Unix, имя
    return rar5_block(2, 0x0002, fields, data)


def rar5(entries):
    out = RAR5_MARK + rar5_block(1, 0, vint(0))
    for name, data in entries:
        out += rar5_file(name, data)
    return out + rar5_block(5, 0, vint(0))


def main(dest):
    os.makedirs(dest, exist_ok=True)

    def w(name, blob):
        with open(os.path.join(dest, name), "wb") as f:
            f.write(blob)

    # 1. RAR4, несколько файлов в корне → папка с именем архива
    w("несколько файлов.rar", rar4([
        ("привет.txt", "Привет из RAR4!\n".encode()),
        ("readme.txt", b"second file\n"),
    ]))
    # 2. RAR4, одна папка верхнего уровня → кладётся рядом без лишней вложенности
    w("папка внутри.rar", rar4([
        ("Документы", b"", 0, 0, 0, True),
        ("Документы/файл.txt", "файл в папке\n".encode()),
        ("Документы/вложенная/ещё.txt", "глубже\n".encode()),
    ]))
    # 3. RAR5, один файл
    w("отчёт.rar", rar5([("отчёт.txt", "RAR5 работает ✓\n".encode())]))
    # 4. RAR4, многотомный (part1/part2), файл разрезан между томами
    big = os.urandom(150_000)
    a, b = big[:90_000], big[90_000:]
    vol = 0x0001 | 0x0010  # том + новая схема имён
    p1 = RAR4_MARK + rar4_main(vol | 0x0100) + \
        rar4_file("большой.bin", a, len(big), zlib.crc32(a), 0x02) + rar4_end(0x0001)
    p2 = RAR4_MARK + rar4_main(vol) + \
        rar4_file("большой.bin", b, len(big), zlib.crc32(big), 0x01) + rar4_end()
    w("тома.part1.rar", p1)
    w("тома.part2.rar", p2)
    w("большой.bin.expected", big)
    # 5. Зашифрованный (флаг шифрования у файла)
    w("с паролем.rar", rar4([("секрет.txt", b"\x00" * 32, 32, 0, 0x04)]))
    # 6. Не архив
    w("не архив.rar", "это просто текст\n".encode())


if __name__ == "__main__":
    main(sys.argv[1])
