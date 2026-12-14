//! The Reckless multisigner scheme: every base path of an mr() policy carries all its
//! hashcover backups ([`bwk_bup::Semantic::backups`]), each over the base's keys and
//! locktime. bwk-bup takes whatever backups a caller passes; the plugin only builds and
//! accepts policies of this scheme.

use bwk_bup::{Path, TapPosition};

/// `bases` followed by every backup of each, base by base, under its locktime.
pub fn with_backups(mut bases: Vec<Path>) -> Vec<Path> {
    let backups: Vec<Path> = bases
        .iter()
        .flat_map(|base| {
            base.semantic().backups().into_iter().map(|semantic| {
                Path::new(
                    semantic,
                    base.locktime().clone(),
                    TapPosition::TapTree(vec![]),
                )
            })
        })
        .collect();
    bases.extend(backups);
    bases
}

/// Whether `paths` carry exactly the backups [`with_backups`] gives their base paths.
pub fn check_backups(paths: &[Path]) -> Result<(), String> {
    let mut backups: Vec<&Path> = paths.iter().filter(|p| is_backup(p)).collect();
    for base in paths.iter().filter(|p| !is_backup(p)) {
        for semantic in base.semantic().backups() {
            let found = backups
                .iter()
                .position(|b| *b.semantic() == semantic && b.locktime() == base.locktime())
                .ok_or("a spend path lacks one of its backups")?;
            backups.swap_remove(found);
        }
    }
    if !backups.is_empty() {
        return Err("a backup has no spend path to back".into());
    }
    Ok(())
}

fn is_backup(path: &Path) -> bool {
    path.semantic().backed().is_some()
}
