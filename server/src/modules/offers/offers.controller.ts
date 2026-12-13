import { Body, Controller, Delete, Get, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { OffersService } from './offers.service';
import { CreateOfferDto } from './dto/create-offer.dto';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard';
import { RolesGuard } from '../auth/guards/roles.guard';
import { Roles } from '../auth/decorators/roles.decorator';

@ApiTags('Offers')
@Controller('offers')
export class OffersController {
  constructor(private readonly offersService: OffersService) {}

  @Post()
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('Shopkeeper', 'Admin')
  @ApiOperation({ summary: 'Create and activate a store-wide offer for your shop' })
  async createOffer(@Req() req: any, @Body() createOfferDto: CreateOfferDto) {
    return this.offersService.createOffer(req.user._id, createOfferDto);
  }

  @Get('my')
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('Shopkeeper', 'Admin')
  @ApiOperation({ summary: 'Get all offers for the current shopkeeper' })
  async getMyOffers(@Req() req: any) {
    return this.offersService.getMyOffers(req.user._id);
  }

  @Delete(':id')
  @ApiBearerAuth()
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('Shopkeeper', 'Admin')
  @ApiOperation({ summary: 'Deactivate an offer for your shop' })
  async deactivateOffer(@Req() req: any, @Param('id') id: string) {
    return this.offersService.deactivateOffer(req.user._id, id);
  }

  @Get('active')
  @ApiOperation({ summary: 'Get all currently active store offers' })
  async getActiveOffers() {
    return this.offersService.getAllActiveOffers();
  }
}

