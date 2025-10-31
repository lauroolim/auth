import { DataSource, DataSourceOptions } from 'typeorm';

export const dataSourceOptions: DataSourceOptions = {
  type: 'postgres',
  host: process.env.DB_HOST || 'localhost',
  port: parseInt(process.env.DB_PORT || '5432'),
  username: process.env.DB_USER || 'oauth_user',
  password: process.env.DB_PASSWORD || 'oauth_password',
  database: process.env.DB_NAME || 'oauth',
  entities: ['dist/**/*.entity{.ts,.js}'],
  synchronize: true,
  logging: false,
};

const dataSource = new DataSource(dataSourceOptions);

export default dataSource;
