import { createApp } from 'vue'
import { createWebHistory } from 'vue-router'
import '@fontsource-variable/roboto'
import App from './App.vue'
import { makeRouter } from './router'
import './styles/base.css'

createApp(App).use(makeRouter(createWebHistory())).mount('#app')
