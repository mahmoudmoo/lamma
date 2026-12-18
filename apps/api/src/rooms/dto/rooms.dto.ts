import { JoinRoomBodySchema, RoomIdParamSchema } from '@lamma/shared';

import { createZodDto } from '../../common/validation/zod-dto';

export class JoinRoomDto extends createZodDto(JoinRoomBodySchema) {}
export class RoomIdParamDto extends createZodDto(RoomIdParamSchema) {}
