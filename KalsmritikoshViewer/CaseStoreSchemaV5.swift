//
//  CaseStoreSchemaV5.swift
//  KalsmritikoshViewer
//
//  3D kit (owner instructions 2026-12-15) §6.2 item 2, gap 1 approved by the owner on 2026-12-16 — the case store's fifth
//  schema version: a chronology line's typed money identity, so the shared settlement rule (SyncCore/CaseDomain/
//  CaseSettlementRule.swift) can confirm a credit's original on this device as it does on the Mac:
//    account                   the account the line belongs to, as its source states it ("Account 7718")
//    transaction_id            the line's own source-native transaction ID within that account ("P-42", "R-19")
//    original_transaction_id   for a credit only: the transaction the person read the source as naming ("Reverses P-42")
//
//  The original is never taken from this column alone: the rule links a credit only when an authorised, versioned,
//  current citation of the line names that ID, in the same account and currency, within the original's amount. Empty or
//  NULL means "not recorded" (every line written before v5). The columns are added in place (ALTER TABLE ADD COLUMN), so
//  an older reader's column list still reads the table, and a package from an older device (rows without these keys)
//  still applies here; rows made here carry the new keys to every copy (CaseStoreSync reads every column). Applied like
//  the others: a rollback copy, one transaction, a savepoint.
//

import Foundation

nonisolated extension CaseStoreSchema {
    static let v5 = """
    ALTER TABLE chronology ADD COLUMN account TEXT;
    ALTER TABLE chronology ADD COLUMN transaction_id TEXT;
    ALTER TABLE chronology ADD COLUMN original_transaction_id TEXT;
    """
}
