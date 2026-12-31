//! Format adapters handle bytes only. All tree construction, member naming
//! and filesystem effects go through the shared plan and authorized handles.
use super::{
    Context, Create, Extract, Result, fs, input, invalid, limit,
    plan::{MAX_ENTRIES, Plan},
    save, unsafe_entry,
};
use crate::permissions::Access;
use flate2::{Compression, bufread::GzDecoder, write::GzEncoder};
use std::io::{Cursor, Read, Write};
use zip::{ZipArchive, ZipWriter, write::SimpleFileOptions};

pub(super) fn zip_create(ctx: &Context, arg: Create) -> Result<u64> {
    let plan = Plan::collect(ctx, &arg)?;
    let mut zip = ZipWriter::new(Cursor::new(Vec::new()));
    let options = SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated);
    for (name, data) in plan.entries {
        if let Some(bytes) = data {
            zip.start_file(name, options).map_err(|_| invalid())?;
            zip.write_all(&bytes).map_err(|_| invalid())?;
        } else {
            zip.add_directory(name, SimpleFileOptions::default())
                .map_err(|_| invalid())?;
        }
    }
    let bytes = zip.finish().map_err(|_| invalid())?.into_inner();
    save(ctx, &arg.destination, &bytes)
}

pub(super) fn zip_extract(ctx: &Context, arg: Extract) -> Result<u64> {
    let bytes = input(ctx, &arg)?;
    let mut zip = ZipArchive::new(Cursor::new(bytes)).map_err(|_| invalid())?;
    if zip.len() > MAX_ENTRIES {
        return Err(limit());
    }
    if zip.has_duplicate_names() {
        return Err(unsafe_entry());
    }
    // Check both local and central records before trusting the index. This
    // also rejects overlapping compressed ranges and hidden local entries.
    zip.validate_header_consistency().map_err(|_| invalid())?;
    let mut plan = Plan::default();
    for index in 0..zip.len() {
        let entry = zip.by_index(index).map_err(|_| invalid())?;
        let name = std::str::from_utf8(entry.name_raw())
            .map_err(|_| unsafe_entry())?
            .to_owned();
        let kind = entry.unix_mode().unwrap_or_default() & 0o170000;
        let dir = entry.is_dir();
        if entry.is_symlink()
            || entry.encrypted()
            || (kind != 0 && kind != if dir { 0o040000 } else { 0o100000 })
        {
            return Err(unsafe_entry());
        }
        plan.add(&name, dir, entry.size(), entry)?;
    }
    plan.publish(ctx, &arg.destination)
}

pub(super) fn tar_create(ctx: &Context, arg: Create) -> Result<u64> {
    let plan = Plan::collect(ctx, &arg)?;
    let mut tar = tar::Builder::new(Vec::new());
    for (name, data) in plan.entries {
        // Fixed metadata keeps host owner IDs, timestamps and permissions
        // out of the archive. Never generate extension records implicitly.
        let mut header = tar::Header::new_ustar();
        header.set_path(name).map_err(|_| invalid())?;
        let dir = data.is_none();
        let bytes = data.unwrap_or_default();
        header.set_entry_type(if dir {
            tar::EntryType::Directory
        } else {
            tar::EntryType::Regular
        });
        header.set_mode(if dir { 0o755 } else { 0o644 });
        header.set_mtime(0);
        header.set_size(bytes.len() as u64);
        header.set_cksum();
        tar.append(&header, bytes.as_slice())
            .map_err(|_| invalid())?;
    }
    let bytes = tar.into_inner().map_err(|_| invalid())?;
    save(ctx, &arg.destination, &bytes)
}

pub(super) fn tar_extract(ctx: &Context, arg: Extract) -> Result<u64> {
    let bytes = input(ctx, &arg)?;
    let mut tar = tar::Archive::new(bytes.as_slice());
    let mut plan = Plan::default();
    let mut end = 0;
    // Raw iteration exposes extension records instead of applying path,
    // link or sparse-file overrides outside the shared validation policy.
    for entry in tar.entries().map_err(|_| invalid())?.raw(true) {
        let entry = entry.map_err(|_| invalid())?;
        let header = entry.header();
        let kind = header.entry_type();
        if !(kind.is_dir() || kind.is_file())
            || header.as_old().name.contains(&b'\\')
            || header.as_ustar().is_some_and(|h| h.prefix.contains(&b'\\'))
        {
            return Err(unsafe_entry());
        }
        let name =
            String::from_utf8(header.path_bytes().into_owned()).map_err(|_| unsafe_entry())?;
        let start = entry.raw_file_position() as usize;
        let size = entry.size();
        plan.add(&name, kind.is_dir(), size, entry)?;
        end = start + (size as usize).next_multiple_of(512);
    }
    // A streaming TAR reader accepts clean EOF without the end records.
    // Require both zero blocks and reject any appended second archive.
    let tail = bytes.get(end..).ok_or_else(invalid)?;
    if tail.len() < 1024 || !tail.len().is_multiple_of(512) || tail.iter().any(|&b| b != 0) {
        return Err(invalid());
    }
    plan.publish(ctx, &arg.destination)
}

pub(super) fn compress(ctx: &Context, arg: Create) -> Result<u64> {
    ctx.locate(&arg.destination, Access::Write)?;
    let bytes = fs::bounded(fs::open(ctx, &arg.source)?)?;
    let mut encoder = GzEncoder::new(Vec::new(), Compression::default());
    encoder.write_all(&bytes).map_err(|_| invalid())?;
    save(
        ctx,
        &arg.destination,
        &encoder.finish().map_err(|_| invalid())?,
    )
}

pub(super) fn decompress(ctx: &Context, arg: Extract) -> Result<u64> {
    let bytes = input(ctx, &arg)?;
    let mut decoder = GzDecoder::new(bytes.as_slice());
    let mut out = Vec::new();
    decoder
        .by_ref()
        .take(fs::MAX_BYTES + 1)
        .read_to_end(&mut out)
        .map_err(|_| invalid())?;
    if out.len() as u64 > fs::MAX_BYTES {
        return Err(limit());
    }
    // Never silently ignore a second member or trailing garbage. A bufread
    // decoder leaves unread bytes in the original slice after checking CRC.
    if !decoder.into_inner().is_empty() {
        return Err(invalid());
    }
    save(ctx, &arg.destination, &out)
}
