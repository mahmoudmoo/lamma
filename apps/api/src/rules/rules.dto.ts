import { RulesBodySchema } from '@lamma/shared';

import { createZodDto } from '../common/validation/zod-dto';

export class RulesBodyDto extends createZodDto(RulesBodySchema) {}
