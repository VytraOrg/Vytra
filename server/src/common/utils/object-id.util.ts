import { Types } from 'mongoose';

/**
 * Returns both string and ObjectId forms for a MongoDB identifier so queries
 * against Mixed-typed schema paths match documents stored as either type.
 */
export function toObjectIdVariants(id: unknown): (string | Types.ObjectId)[] {
  if (!id) return [];
  const raw = (id as { _id?: unknown })?._id ?? id;
  const str = raw.toString();
  if (!str) return [];

  const variants: (string | Types.ObjectId)[] = [str];
  if (/^[0-9a-fA-F]{24}$/.test(str)) {
    variants.push(new Types.ObjectId(str));
  }
  return variants;
}

