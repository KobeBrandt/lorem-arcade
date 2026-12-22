import pluginVue from 'eslint-plugin-vue'
import { defineConfigWithVueTs, vueTsConfigs } from '@vue/eslint-config-typescript'

const MAX_FUNCTION_LINES = 20

export default defineConfigWithVueTs(
  { ignores: ['dist', 'public'] },
  pluginVue.configs['flat/essential'],
  vueTsConfigs.recommended,
  {
    files: ['src/**', 'scripts/**'],
    rules: { 'max-lines-per-function': ['error', { max: MAX_FUNCTION_LINES, skipComments: true }] },
  },
)
