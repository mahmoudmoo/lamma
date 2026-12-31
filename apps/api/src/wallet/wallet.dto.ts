import { LookIdParamSchema } from '@lamma/shared';

import { createZodDto } from '../common/validation/zod-dto';

export class LookIdParamDto extends createZodDto(LookIdParamSchema) {}
