import {
  FriendRequestBoxQuerySchema,
  FriendRequestIdParamSchema,
  FriendUserIdParamSchema,
  SendFriendRequestBodySchema,
  UserSearchQuerySchema,
} from '@lamma/shared';

import { createZodDto } from '../../common/validation/zod-dto';

export class UserSearchQueryDto extends createZodDto(UserSearchQuerySchema) {}
export class SendFriendRequestDto extends createZodDto(SendFriendRequestBodySchema) {}
export class FriendRequestBoxQueryDto extends createZodDto(FriendRequestBoxQuerySchema) {}
export class FriendRequestIdParamDto extends createZodDto(FriendRequestIdParamSchema) {}
export class FriendUserIdParamDto extends createZodDto(FriendUserIdParamSchema) {}
