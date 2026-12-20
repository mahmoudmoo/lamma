import { MatchHistoryQuerySchema, MatchIdParamSchema } from '@lamma/shared';

import { createZodDto } from '../common/validation/zod-dto';

export class MatchHistoryQueryDto extends createZodDto(MatchHistoryQuerySchema) {}
export class MatchIdParamDto extends createZodDto(MatchIdParamSchema) {}
