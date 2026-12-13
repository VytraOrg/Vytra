import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Types } from 'mongoose';

export type OrderDocument = Order & Document;

@Schema()
class OrderItem {
  @Prop({ type: Types.ObjectId, ref: 'Product', required: true })
  productId: Types.ObjectId;

  @Prop({ required: true })
  name: string;

  @Prop({ required: true })
  price: number;

  @Prop({ required: true })
  quantity: number;
}

@Schema({ timestamps: true })
export class Order {
  @Prop({ type: Types.ObjectId, ref: 'User', required: true })
  userId: Types.ObjectId;

  @Prop({ type: [OrderItem], required: true })
  items: OrderItem[];

  @Prop({ required: true })
  totalAmount: number;

  @Prop({ default: 0 })
  subtotal?: number;

  @Prop({ default: 0 })
  discountAmount?: number;

  @Prop({ type: [Object], default: [] })
  appliedOffers?: any[];

  @Prop({ required: true, enum: ['Placed', 'Pending', 'Processing', 'Accepted', 'Dispatched', 'Delivered', 'Cancelled'], default: 'Placed' })
  status: string;

  @Prop({ type: Object })
  deliveryAddress: any;
}

export const OrderSchema = SchemaFactory.createForClass(Order);
OrderSchema.index({ userId: 1, createdAt: -1 });
OrderSchema.index({ 'items.productId': 1 });
