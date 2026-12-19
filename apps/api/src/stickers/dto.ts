import { StickerIdParamSchema } from '@lamma/shared';

import { createZodDto } from '../common/validation/zod-dto';

export class StickerIdParamDto extends createZodDto(StickerIdParamSchema) {}
