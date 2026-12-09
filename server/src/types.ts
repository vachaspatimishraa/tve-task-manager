export type UserRole = 'super_admin' | 'admin' | 'user';
export type AuthProvider = 'local' | 'google' | 'both';
export type TaskPriority = 'low' | 'medium' | 'high' | 'urgent';
export type TaskStatus = 'pending' | 'in_progress' | 'completed';
export type OtpChannel = 'email';
export type OtpPurpose = 'signup' | 'password_reset';
export type AttachmentType = 'task_doc' | 'completion_proof';

export interface UserRow {
  id: number;
  name: string;
  email: string;
  phone: string | null;
  password_hash: string | null;
  google_sub: string | null;
  auth_provider: AuthProvider;
  role: UserRole;
  department: string;
  can_add_task: number;
  can_assign_task: number;
  email_verified: number;
  phone_verified: number;
  is_active: number;
  must_change_password: number;
  promoted_by: number | null;
  promoted_at: string | null;
  created_at: string;
  updated_at: string;
}

export interface SafeUser {
  id: number;
  name: string;
  email: string;
  phone: string | null;
  authProvider: AuthProvider;
  role: UserRole;
  department: string;
  canAddTask: boolean;
  canAssignTask: boolean;
  emailVerified: boolean;
  phoneVerified: boolean;
  isActive: boolean;
  mustChangePassword: boolean;
  promotedBy: number | null;
  promotedAt: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface TaskRow {
  id: number;
  title: string;
  description: string;
  priority: TaskPriority;
  category_id: number | null;
  category_name: string;
  due_date: string;
  due_time: string;
  due_at: string;
  status: TaskStatus;
  created_by: number;
  assigned_to: number | null;
  assigned_by: number | null;
  assigned_at: string | null;
  completed_by: number | null;
  completed_at: string | null;
  completion_note: string | null;
  deleted_at: string | null;
  deleted_by: number | null;
  created_at: string;
  updated_at: string;
}

export interface AttachmentRow {
  id: number;
  task_id: number;
  uploaded_by: number;
  attachment_type: AttachmentType;
  original_name: string;
  stored_name: string;
  mime_type: string;
  size_bytes: number;
  created_at: string;
}

declare global {
  namespace Express {
    interface Request {
      user?: SafeUser;
    }
  }
}
