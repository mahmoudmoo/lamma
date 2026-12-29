import { CreateRoomBodySchema, JoinRoomBodySchema, RoomIdParamSchema } from '@lamma/shared';

import { createZodDto } from '../../common/validation/zod-dto';

export class CreateRoomDto extends createZodDto(CreateRoomBodySchema) {}
export class JoinRoomDto extends createZodDto(JoinRoomBodySchema) {}
export class RoomIdParamDto extends createZodDto(RoomIdParamSchema) {}
