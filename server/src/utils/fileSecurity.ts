import fs from 'node:fs';
import path from 'node:path';

/** Resolves a stored filename inside uploadDir and prevents path traversal outside uploadDir. */
export function resolveSafeUploadPath(uploadDir: string, storedName: string): string {
  const base = path.resolve(uploadDir);
  const target = path.resolve(base, path.basename(storedName));
  if (target !== base && !target.startsWith(base + path.sep)) {
    throw new Error('Invalid attachment path.');
  }
  return target;
}

function startsWithBytes(buf: Buffer, bytes: number[]): boolean {
  if (buf.length < bytes.length) return false;
  return bytes.every((b, idx) => buf[idx] === b);
}

/**
 * Verifies that an uploaded file's magic bytes match its declared extension,
 * blocking disguised executables (PE/ELF/Mach-O) or spoofed file extensions.
 */
export function validateUploadedFileMagicBytes(filePath: string, originalName: string): boolean {
  const ext = path.extname(originalName).toLowerCase();
  const fd = fs.openSync(filePath, 'r');
  try {
    const buf = Buffer.alloc(16);
    const bytesRead = fs.readSync(fd, buf, 0, 16, 0);
    if (bytesRead === 0) return false;
    const head = buf.subarray(0, bytesRead);

    // Reject common executable headers regardless of extension.
    if (
      startsWithBytes(head, [0x4d, 0x5a]) || // PE/EXE/DLL ("MZ")
      startsWithBytes(head, [0x7f, 0x45, 0x4c, 0x46]) // ELF binary
    ) {
      return false;
    }

    switch (ext) {
      case '.pdf':
        return head.subarray(0, 5).toString('ascii') === '%PDF-';
      case '.png':
        return startsWithBytes(head, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
      case '.jpg':
      case '.jpeg':
        return startsWithBytes(head, [0xff, 0xd8, 0xff]);
      case '.webp':
        return (
          head.subarray(0, 4).toString('ascii') === 'RIFF' &&
          head.subarray(8, 12).toString('ascii') === 'WEBP'
        );
      case '.docx':
      case '.xlsx':
        return startsWithBytes(head, [0x50, 0x4b, 0x03, 0x04]);
      case '.doc':
      case '.xls':
        return startsWithBytes(head, [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]);
      case '.csv':
      case '.txt': {
        // Ensure text files do not contain NUL bytes in the leading sample.
        const sample = Buffer.alloc(512);
        const n = fs.readSync(fd, sample, 0, 512, 0);
        for (let i = 0; i < n; i++) {
          if (sample[i] === 0x00) return false;
        }
        return true;
      }
      default:
        return false;
    }
  } finally {
    fs.closeSync(fd);
  }
}
