import { GameTypeQuerySchema, RulesBodySchema } from '@lamma/shared';

import { createZodDto } from '../common/validation/zod-dto';

export class RulesBodyDto extends createZodDto(RulesBodySchema) {}
export class GameTypeQueryDto extends createZodDto(GameTypeQuerySchema) {}
