const nodemailer = require('nodemailer');
const createTransporter = () => {
  if (!process.env.GMAIL_USER || !process.env.GMAIL_APP_PASSWORD) return null;
  return nodemailer.createTransport({ service:'gmail', auth:{ user:process.env.GMAIL_USER, pass:process.env.GMAIL_APP_PASSWORD } });
};
const sendEmail = async (options) => {
  try {
    const t = createTransporter();
    if (!t) { console.log('📧 Email not configured'); return false; }
    await t.sendMail({ from:`"LMS Platform" <${process.env.GMAIL_USER}>`, to:options.to, subject:options.subject, text:options.text, html:options.html||options.text });
    return true;
  } catch(e){ console.error('📧 Email error:',e.message); return false; }
};
const sendNotificationEmail = async (user, type, data) => {
  if (!user.emailAlertsEnabled) return false;
  let subject='', text='';
  switch(type){
    case 'enrollment': subject=`Enrolled in: ${data.courseName}`; text=`Hello ${user.name},\n\nYou have been enrolled in "${data.courseName}".${data.deadline?'\nDeadline: '+new Date(data.deadline).toLocaleDateString():''}${data.isMandatory?'\nThis is mandatory.':''}\n\nStart learning!`; break;
    case 'deadline': subject=`Deadline Reminder: ${data.courseName}`; text=`Hello ${user.name},\n\n"${data.courseName}" is due on ${new Date(data.deadline).toLocaleDateString()}.`; break;
    case 'appeal_update': subject=`Appeal ${data.status}: ${data.courseName}`; text=`Hello ${user.name},\n\nAppeal for "${data.lessonTitle}" in "${data.courseName}" has been ${data.status}.\n${data.comment?'Comment: '+data.comment:''}`; break;
    case 'grading': subject=`Assessment Graded: ${data.courseName}`; text=`Hello ${user.name},\n\n"${data.lessonTitle}" graded: ${data.score}% — ${data.passed?'Passed':'Failed'}.\n${data.feedback?'Feedback: '+data.feedback:''}`; break;
    default: subject=data.title||'LMS Notification'; text=data.message||'You have a new notification.';
  }
  return await sendEmail({ to:user.email, subject, text });
};
module.exports = { sendEmail, sendNotificationEmail };
