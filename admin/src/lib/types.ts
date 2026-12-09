export type StaffRole = "admin" | "reviewer" | "lecturer";
export type ReviewStatus = "pending" | "needs_review" | "approved" | "rejected";

export interface Me {
  role: StaffRole;
  full_name: string;
  lecturer_id: string | null;
  email: string;
  university_id: string;
}

export interface QueueItem {
  id: string;
  space_id: string;
  course_code: string;
  library_title: string;
  kind: string;
  title: string;
  description: string;
  url: string | null;
  storage_path: string | null;
  mime_type: string | null;
  size_bytes: number | null;
  uploader_email: string | null;
  review_status: ReviewStatus;
  check_verdict: "accept" | "reject" | "unsure" | null;
  check_confidence: number | null;
  check_reason: string | null;
  review_note: string | null;
  reviewed_at: string | null;
  created_at: string;
}

export interface Overview {
  users: number;
  users_7d: number;
  libraries: number;
  resources: number;
  resources_7d: number;
  review_pending: number;
  review_needs_human: number;
  approved: number;
  rejected: number;
  auto_decided: number;
  lecturers: number;
  ratings: number;
  posts: number;
  posts_hidden: number;
  listings: number;
  listings_hidden: number;
  emails_queued: number;
  emails_failed: number;
  uploads_by_day: { day: string; count: number }[];
}

export interface Lecturer {
  id: string;
  name: string;
  department: string;
  email: string | null;
  phone: string | null;
  office: string;
  office_hours: string;
}
