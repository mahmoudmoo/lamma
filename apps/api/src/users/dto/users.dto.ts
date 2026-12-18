import { UpdateProfileBodySchema, UsernameAvailabilityQuerySchema } from '@lamma/shared';

import { createZodDto } from '../../common/validation/zod-dto';

export class UpdateProfileDto extends createZodDto(UpdateProfileBodySchema) {}
export class UsernameAvailabilityQueryDto extends createZodDto(UsernameAvailabilityQuerySchema) {}
