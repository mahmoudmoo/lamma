import { Controller, Get, HttpCode, HttpStatus, Param, Post } from '@nestjs/common';

import type { Wallet } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { LookIdParamDto } from './wallet.dto';
import { WalletService } from './wallet.service';

import type { AuthPrincipal } from '../auth/principal';

/** The signed-in player's rating, coins and table looks, and the shop that sells looks (Dec 31). */
@Controller()
export class WalletController {
  constructor(private readonly wallets: WalletService) {}

  /** 200 `{ rating, coins, looks }`. */
  @Get('me/wallet')
  wallet(@CurrentUser() principal: AuthPrincipal): Promise<Wallet> {
    return this.wallets.wallet(principal.userId);
  }

  /** 200 the wallet after buying · 404 a look not for sale · 409 NOT_ENOUGH_COINS. */
  @Post('shop/looks/:lookId')
  @HttpCode(HttpStatus.OK)
  buyLook(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: LookIdParamDto,
  ): Promise<Wallet> {
    return this.wallets.buyLook(principal.userId, params.lookId);
  }
}
