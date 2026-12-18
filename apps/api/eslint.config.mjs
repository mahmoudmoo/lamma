import { node } from '@lamma/config/eslint/node';

export default [...node({ tsconfigRootDir: import.meta.dirname })];
