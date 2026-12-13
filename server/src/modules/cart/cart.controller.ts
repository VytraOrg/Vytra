import { Controller, Get, Post, Delete, Body, Param, UseGuards, Request } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiBearerAuth } from '@nestjs/swagger';
import { CartService } from './cart.service';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { AddToCartDto } from './dto/add-to-cart.dto';

@ApiTags('Cart')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('cart')
export class CartController {
  constructor(private readonly cartService: CartService) {}

  @Get()
  @ApiOperation({ summary: 'Get current user cart' })
  async getCart(@Request() req) {
    const cart = await this.cartService.getCart(req.user._id);
    return this.cartService.enrichCartWithOffers(cart);
  }

  @Post('items')
  @ApiOperation({ summary: 'Add item to cart' })
  async addItem(@Request() req, @Body() addToCartDto: AddToCartDto) {
    const cart = await this.cartService.addItem(req.user._id, addToCartDto.productId, addToCartDto.quantity);
    return this.cartService.enrichCartWithOffers(cart);
  }

  @Delete('items/:productId')
  @ApiOperation({ summary: 'Remove item from cart' })
  async removeItem(@Request() req, @Param('productId') productId: string) {
    const cart = await this.cartService.removeItem(req.user._id, productId);
    return this.cartService.enrichCartWithOffers(cart);
  }

  @Delete()
  @ApiOperation({ summary: 'Discard all items in the current user cart' })
  async clearCart(@Request() req) {
    const cart = await this.cartService.clearCart(req.user._id);
    return this.cartService.enrichCartWithOffers(cart);
  }
}
