import { escapeHtml } from '../utils/format.js';

/**
 * Normalize KYC status so missing/null/not_submitted never displays as "Suspended".
 */
export function normalizeKycStatus(rawKyc, accountStatus = '') {
  const k = String(rawKyc || '').trim().toLowerCase();
  if (!k || k === 'not_submitted' || k === 'not_uploaded' || k === 'none' || k === 'null') {
    return 'not_uploaded';
  }
  if (k === 'verified' || k === 'gstin_verified' || k === 'approved' || k === 'completed') {
    return 'verified';
  }
  if (k === 'pending' || k === 'kyc_pending' || k === 'under_review') {
    return 'pending';
  }
  if (k === 'rejected' || k === 'flagged') {
    return 'rejected';
  }
  if (k === 'suspended' || k === 'banned') {
    return accountStatus === 'suspended' || accountStatus === 'banned' ? 'suspended' : 'rejected';
  }
  return 'pending';
}

const BADGE_MAP = {
  verified: { cls: 'badge-success', text: '✓ Verified' },
  completed: { cls: 'badge-success', text: 'Completed' },
  live: { cls: 'badge-success', text: 'Live' },
  active: { cls: 'badge-success', text: 'Active' },
  ready: { cls: 'badge-success', text: 'Ready' },
  approved: { cls: 'badge-success', text: 'Approved' },
  released: { cls: 'badge-success', text: 'Released' },
  pending: { cls: 'badge-pending', text: 'Pending' },
  kyc_pending: { cls: 'badge-pending', text: 'Pending' },
  under_review: { cls: 'badge-pending', text: 'Under Review' },
  pending_review: { cls: 'badge-pending', text: 'Pending Review' },
  not_uploaded: { cls: 'badge-not-uploaded', text: 'Not Uploaded' },
  rejected: { cls: 'badge-rejected', text: 'Rejected' },
  flagged: { cls: 'badge-rejected', text: 'Flagged' },
  suspended: { cls: 'badge-rejected', text: 'Suspended' },
  banned: { cls: 'badge-rejected', text: 'Banned' },
  frozen: { cls: 'badge-rejected', text: 'Frozen' },
  cancelled: { cls: 'badge-rejected', text: 'Cancelled' },
  paused: { cls: 'badge-neutral', text: 'Paused' },
  taken_down: { cls: 'badge-neutral', text: 'Taken Down' },
};

export function renderStatusBadge(status, labelOverride = '') {
  const key = String(status || 'pending').trim().toLowerCase();
  const cfg = BADGE_MAP[key] || { cls: 'badge-neutral', text: status || 'Unknown' };
  const label = labelOverride || cfg.text;
  return `<span class="badge ${cfg.cls}">${escapeHtml(label)}</span>`;
}

export function renderKycBadge(rawKyc, accountStatus = '') {
  const norm = normalizeKycStatus(rawKyc, accountStatus);
  return renderStatusBadge(norm);
}
