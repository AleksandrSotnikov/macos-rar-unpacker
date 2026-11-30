/*
 * rarx — распаковка архивов через libarchive, которая уже встроена в macOS.
 * Понимает RAR4 и RAR5, в том числе многотомные (имя.part1.rar, имя.part2.rar…
 * или имя.rar, имя.r00, имя.r01…), а также zip, 7z, tar и другие форматы.
 *
 * Использование: rarx <папка-назначения> <том1> [том2 …]
 * Коды выхода:   0 — успех, 1 — ошибка, 2 — распаковано частично, 3 — архив зашифрован.
 */
#include <locale.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

/* Сама библиотека есть в системе (/usr/lib/libarchive.2.dylib), а её заголовков
 * в SDK нет, поэтому объявляем нужную часть стабильного C API вручную. */
struct archive;
struct archive_entry;

#define ARCHIVE_EOF      1
#define ARCHIVE_OK       0
#define ARCHIVE_WARN   (-20)
#define ARCHIVE_FAILED (-25)
#define ARCHIVE_FATAL  (-30)

#define ARCHIVE_EXTRACT_TIME                   0x0004
#define ARCHIVE_EXTRACT_SECURE_SYMLINKS        0x0100
#define ARCHIVE_EXTRACT_SECURE_NODOTDOT        0x0200
#define ARCHIVE_EXTRACT_SECURE_NOABSOLUTEPATHS 0x10000

struct archive *archive_read_new(void);
int archive_read_support_filter_all(struct archive *);
int archive_read_support_format_all(struct archive *);
int archive_read_open_filenames(struct archive *, const char **, size_t);
int archive_read_next_header(struct archive *, struct archive_entry **);
int archive_read_extract2(struct archive *, struct archive_entry *, struct archive *);
int archive_read_free(struct archive *);
struct archive *archive_write_disk_new(void);
int archive_write_disk_set_options(struct archive *, int);
int archive_write_disk_set_standard_lookup(struct archive *);
int archive_write_free(struct archive *);
const char *archive_error_string(struct archive *);
const char *archive_entry_pathname(struct archive_entry *);
int archive_entry_is_encrypted(struct archive_entry *);

static const char *err(struct archive *a) {
    const char *m = archive_error_string(a);
    return m ? m : "неизвестная ошибка";
}

static int is_encryption_error(const char *m) {
    return strstr(m, "ncrypt") || strstr(m, "assword") || strstr(m, "assphrase");
}

int main(int argc, char **argv) {
    if (argc < 3) {
        fprintf(stderr, "usage: rarx DEST VOLUME...\n");
        return 1;
    }
    setlocale(LC_ALL, "en_US.UTF-8"); /* имена файлов на macOS — всегда UTF-8 */

    const char *dest = argv[1];
    const char **volumes = (const char **)&argv[2]; /* argv заканчивается NULL */

    struct archive *in = archive_read_new();
    archive_read_support_filter_all(in);
    archive_read_support_format_all(in);
    /* Несколько файлов читаются как один непрерывный поток — так libarchive
     * и собирает многотомные RAR. */
    if (archive_read_open_filenames(in, volumes, 1 << 16) != ARCHIVE_OK) {
        const char *m = err(in);
        fprintf(stderr, "%s\n", m);
        archive_read_free(in);
        return is_encryption_error(m) ? 3 : 1;
    }
    if (chdir(dest) != 0) {
        perror(dest);
        archive_read_free(in);
        return 1;
    }

    struct archive *out = archive_write_disk_new();
    /* Без ARCHIVE_EXTRACT_PERM права берутся с учётом umask; SECURE_* не дают
     * архиву писать за пределы папки назначения. */
    archive_write_disk_set_options(out, ARCHIVE_EXTRACT_TIME |
                                        ARCHIVE_EXTRACT_SECURE_SYMLINKS |
                                        ARCHIVE_EXTRACT_SECURE_NODOTDOT |
                                        ARCHIVE_EXTRACT_SECURE_NOABSOLUTEPATHS);
    archive_write_disk_set_standard_lookup(out);

    int status = 0, extracted = 0;
    for (;;) {
        struct archive_entry *entry;
        int r = archive_read_next_header(in, &entry);
        if (r == ARCHIVE_EOF)
            break;
        if (r < ARCHIVE_WARN) {
            const char *m = err(in);
            fprintf(stderr, "%s\n", m);
            if (is_encryption_error(m)) { status = 3; break; }
            status = extracted ? 2 : 1;
            if (r == ARCHIVE_FATAL) break;
            continue;
        }
        if (archive_entry_is_encrypted(entry)) {
            fprintf(stderr, "%s: файл зашифрован\n", archive_entry_pathname(entry));
            status = 3;
            break;
        }
        r = archive_read_extract2(in, entry, out);
        if (r < ARCHIVE_WARN) {
            const char *m = err(in);
            fprintf(stderr, "%s: %s\n", archive_entry_pathname(entry), m);
            if (is_encryption_error(m)) { status = 3; break; }
            status = 2;
            if (r == ARCHIVE_FATAL) break;
            continue;
        }
        extracted++;
    }

    archive_write_free(out); /* заодно выставляет даты папкам */
    archive_read_free(in);
    return status;
}
